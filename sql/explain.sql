SET search_path TO olist;
-- Запрос 1
EXPLAIN (ANALYZE, BUFFERS)
WITH seller_totals AS (
    SELECT oi.seller_id,
           SUM(oi.price) FILTER (
               WHERE o.status='delivered'
                 AND o.purchase_timestamp >=
                     (SELECT MAX(purchase_timestamp) FROM orders)-INTERVAL '1 year'
           ) AS revenue_last_year,
           SUM(oi.price+oi.freight_value) FILTER (
               WHERE o.status IN ('created', 'approved', 'invoiced', 'processing', 'shipped')
           ) AS unfinished_amount
    FROM order_items oi
    JOIN orders o ON o.order_id=oi.order_id
    GROUP BY oi.seller_id
)
SELECT t.seller_id,
       z.city,
       z.state,
       t.revenue_last_year,
       COALESCE(t.unfinished_amount, 0) AS unfinished_amount
FROM seller_totals t
JOIN sellers s   ON s.seller_id=t.seller_id
JOIN zip_codes z ON z.zip_prefix=s.zip_prefix
WHERE t.revenue_last_year IS NOT NULL
ORDER BY t.revenue_last_year DESC
LIMIT 5;
-- Запрос 2
EXPLAIN (ANALYZE, BUFFERS)
SELECT o.order_id,
       o.status,
       i.items_total,
       COALESCE(p.paid_total, 0) AS paid_total,
       ROUND(COALESCE(p.paid_total, 0)/i.items_total*100, 1) AS paid_pct
FROM orders o
JOIN (SELECT order_id, SUM(price+freight_value) AS items_total
      FROM order_items
      GROUP BY order_id) i ON i.order_id=o.order_id
LEFT JOIN view_order_payments_total p ON p.order_id=o.order_id
WHERE o.status NOT IN ('canceled', 'unavailable')
  AND COALESCE(p.paid_total, 0)<0.8*i.items_total
ORDER BY paid_pct;
-- Запрос 3
EXPLAIN (ANALYZE, BUFFERS)
SELECT COALESCE(pc.category_name_en, p.category_name, 'unknown') AS category,
       COUNT(DISTINCT oi.order_id) AS orders_cnt,
       SUM(oi.price)               AS revenue
FROM order_items oi
JOIN orders o                   ON o.order_id=oi.order_id
JOIN products p                 ON p.product_id=oi.product_id
LEFT JOIN product_categories pc ON pc.category_name=p.category_name
WHERE o.status='delivered'
GROUP BY COALESCE(pc.category_name_en, p.category_name, 'unknown')
ORDER BY revenue DESC
LIMIT 10;
-- Запрос 4
EXPLAIN (ANALYZE, BUFFERS)
WITH monthly AS (
    SELECT DATE_TRUNC('month', o.purchase_timestamp)::date AS month,
           SUM(oi.price) AS revenue
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.status='delivered'
    GROUP BY DATE_TRUNC('month', o.purchase_timestamp)
)
SELECT month,
       revenue,
       SUM(revenue) OVER (ORDER BY month) AS cumulative_revenue
FROM monthly
ORDER BY month;
-- Запрос 6
EXPLAIN (ANALYZE, BUFFERS)
SELECT oi.seller_id,
       COUNT(DISTINCT oi.order_id) AS orders_cnt,
       SUM(oi.price)               AS revenue
FROM order_items oi
JOIN orders o ON o.order_id = oi.order_id
WHERE o.status='delivered'
GROUP BY oi.seller_id
HAVING COUNT(DISTINCT oi.order_id)>100
ORDER BY revenue DESC;
