CREATE OR REPLACE VIEW olist.view_order_payments_total AS
SELECT order_id, SUM(payment_value) AS paid_total
FROM olist.order_payments
GROUP BY order_id;
CREATE MATERIALIZED VIEW olist.mv_seller_showcase AS
WITH seller_orders AS (
    SELECT seller_id, order_id, SUM(price) AS order_revenue
    FROM olist.order_items
    GROUP BY seller_id, order_id
),
order_scores AS (
    SELECT order_id, AVG(review_score::numeric) AS score
    FROM olist.order_reviews
    GROUP BY order_id
)
SELECT s.seller_id,
       z.city,
       z.state,
       COUNT(*) AS orders_cnt,
       SUM(so.order_revenue) AS revenue,
       ROUND(AVG(r.score), 2) AS avg_score,
       CASE
           WHEN AVG(r.score) IS NULL THEN 'NO_DATA'
           WHEN AVG(r.score)<3 THEN 'HIGH'
           WHEN AVG(r.score)<4 THEN 'MEDIUM'
           ELSE 'LOW'
       END AS risk_level
FROM seller_orders AS so
JOIN olist.orders AS o ON o.order_id=so.order_id
JOIN olist.sellers AS s ON s.seller_id=so.seller_id
JOIN olist.zip_codes AS z ON z.zip_prefix=s.zip_prefix
LEFT JOIN order_scores AS r ON r.order_id=so.order_id
WHERE o.status='delivered'
GROUP BY s.seller_id, z.city, z.state;