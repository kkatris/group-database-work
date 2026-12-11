-- 3 Аналитические запросы и витрина данных
SET search_path TO olist;

--Запрос 1. CTE + JOIN
--Цель: ТОП-5 продавцов по выручке за последний год датасета с указанием общей суммы незавершённых заказов за весь период (заказы в статусах created, approved, invoiced, processing, shipped).

WITH seller_totals AS (
    SELECT oi.seller_id,
           SUM(oi.price) FILTER (
               WHERE o.status = 'delivered'
                 AND o.purchase_timestamp >=
                     (SELECT MAX(purchase_timestamp) FROM orders) - INTERVAL '1 year'
           ) AS revenue_last_year,
           SUM(oi.price + oi.freight_value) FILTER (
               WHERE o.status IN ('created', 'approved', 'invoiced', 'processing', 'shipped')
           ) AS unfinished_amount
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id
    GROUP BY oi.seller_id
)
SELECT t.seller_id,
       z.city,
       z.state,
       t.revenue_last_year,
       COALESCE(t.unfinished_amount, 0) AS unfinished_amount
FROM seller_totals t
JOIN sellers s   ON s.seller_id = t.seller_id
JOIN zip_codes z ON z.zip_prefix = s.zip_prefix
WHERE t.revenue_last_year IS NOT NULL
ORDER BY t.revenue_last_year DESC
LIMIT 5;

--Запрос 2. Подзапросы
--Цель: найти заказы, по которым оплачено меньше 80% их стоимости (товары + доставка). Отменённые и недоступные заказы не учитываются.

SELECT o.order_id,
       o.status,
       i.items_total,
       COALESCE(p.paid_total, 0) AS paid_total,
       ROUND(COALESCE(p.paid_total, 0) / i.items_total * 100, 1) AS paid_pct
FROM orders o
JOIN (SELECT order_id, SUM(price + freight_value) AS items_total
      FROM order_items
      GROUP BY order_id) i ON i.order_id = o.order_id
LEFT JOIN view_order_payments_total p ON p.order_id = o.order_id
WHERE o.status NOT IN ('canceled', 'unavailable')
  AND COALESCE(p.paid_total, 0) < 0.8 * i.items_total
ORDER BY paid_pct;

--Запрос 3. JOIN + GROUP BY
--Цель: ТОП-10 категорий товаров по выручке (доставленные заказы).
--Товары без категории показываются как 'unknown'.

SELECT COALESCE(pc.category_name_en, p.category_name, 'unknown') AS category,
       COUNT(DISTINCT oi.order_id) AS orders_cnt,
       SUM(oi.price)               AS revenue
FROM order_items oi
JOIN orders o                   ON o.order_id = oi.order_id
JOIN products p                 ON p.product_id = oi.product_id
LEFT JOIN product_categories pc ON pc.category_name = p.category_name
WHERE o.status = 'delivered'
GROUP BY COALESCE(pc.category_name_en, p.category_name, 'unknown')
ORDER BY revenue DESC
LIMIT 10;

--Запрос 4. Оконная функция SUM() OVER
--Цель: выручка по месяцам оформления доставленных заказов и нарастающий итог.
WITH monthly AS (
    SELECT DATE_TRUNC('month', o.purchase_timestamp)::date AS month,
           SUM(oi.price) AS revenue
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.status = 'delivered'
    GROUP BY DATE_TRUNC('month', o.purchase_timestamp)
)
SELECT month,
       revenue,
       SUM(revenue) OVER (ORDER BY month) AS cumulative_revenue
FROM monthly
ORDER BY month;

--Запрос 5. Оконная функция SUM(COUNT(*)) OVER
--Цель: доля заказов по статусам.
SELECT status,
       COUNT(*) AS orders_cnt,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS share_pct
FROM orders
GROUP BY status
ORDER BY orders_cnt DESC;

--Запрос 6. GROUP BY + HAVING
--Цель: крупные продавцы (более 100 доставленных заказов) и их выручка.
SELECT oi.seller_id,
       COUNT(DISTINCT oi.order_id) AS orders_cnt,
       SUM(oi.price)               AS revenue
FROM order_items oi
JOIN orders o ON o.order_id = oi.order_id
WHERE o.status = 'delivered'
GROUP BY oi.seller_id
HAVING COUNT(DISTINCT oi.order_id) > 100
ORDER BY revenue DESC;

--Запрос 7. Материализованное представление (витрина данных)
--Цель: витрина по продавцам: город, число заказов (нагрузка), выручка,средняя оценка покупателей и уровень риска.
--Уровень риска по средней оценке: ниже 3 - HIGH, ниже 4 - MEDIUM, иначе LOW; если оценок нет - NO_DATA.
--В витрину входят продавцы, у которых есть доставленные заказы.
CREATE MATERIALIZED VIEW mv_seller_showcase AS
SELECT s.seller_id,
       z.city,
       z.state,
       COUNT(*)                     AS orders_cnt,
       SUM(so.order_revenue)        AS revenue,
       ROUND(AVG(r.score), 2)       AS avg_score,
       CASE
           WHEN AVG(r.score) IS NULL THEN 'NO_DATA'
           WHEN AVG(r.score) < 3     THEN 'HIGH'
           WHEN AVG(r.score) < 4     THEN 'MEDIUM'
           ELSE 'LOW'
       END                          AS risk_level
FROM (SELECT seller_id, order_id, SUM(price) AS order_revenue
      FROM order_items
      GROUP BY seller_id, order_id) so
JOIN orders o       ON o.order_id = so.order_id
JOIN sellers s      ON s.seller_id = so.seller_id
JOIN zip_codes z    ON z.zip_prefix = s.zip_prefix
LEFT JOIN (SELECT order_id, AVG(review_score) AS score
           FROM order_reviews
           GROUP BY order_id) r ON r.order_id = so.order_id
WHERE o.status = 'delivered'
GROUP BY s.seller_id, z.city, z.state;

-- Обновление витрины после загрузки новых данных
REFRESH MATERIALIZED VIEW mv_seller_showcase;

-- Работа с витриной: продавцы высокого риска с наибольшей выручкой
SELECT seller_id, city, state, orders_cnt, revenue, avg_score, risk_level
FROM mv_seller_showcase
WHERE risk_level = 'HIGH'
ORDER BY revenue DESC
LIMIT 10;

