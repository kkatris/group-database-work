## 3 Аналитические запросы и витрина данных
SET search_path TO olist;

Запрос 1. CTE + JOIN
Цель: ТОП-5 продавцов по выручке за последний год с указанием общей суммы незавершённых заказов (заказы в статусах created, approved, invoiced, processing, shipped).

WITH seller_totals AS (
    SELECT oi.seller_id,
           SUM(oi.price) FILTER (
               WHERE o.status = 'delivered'
                 AND o.purchase_timestamp >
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

Запрос 2. Подзапросы
Цель: найти заказы, по которым оплачено меньше 80% их стоимости (товары + доставка). Отменённые и недоступные заказы не учитываются.

SELECT o.order_id,
       o.status,
       i.items_total,
       p.paid_total,
       ROUND(p.paid_total / i.items_total * 100, 1) AS paid_pct
FROM orders o
JOIN (SELECT order_id, SUM(price + freight_value) AS items_total
      FROM order_items
      GROUP BY order_id) i ON i.order_id = o.order_id
JOIN (SELECT order_id, SUM(payment_value) AS paid_total
      FROM order_payments
      GROUP BY order_id) p ON p.order_id = o.order_id
WHERE o.status NOT IN ('canceled', 'unavailable')
  AND p.paid_total < 0.8 * i.items_total
ORDER BY paid_pct;

Запрос 3. JOIN + GROUP BY
Цель: ТОП-10 категорий товаров по выручке (доставленные заказы).
Товары без категории показываются как 'unknown'.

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
