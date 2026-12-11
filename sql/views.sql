--- Создание представлений (VIEW) базы данных Olist.

-- Выполняется после schema.sql и seed.sql,
-- перед queries.sql и roles.sql от имени postgres.

BEGIN;

--- 1. Представление общей суммы платежей по каждому заказу

-- Предоставляет агрегированные данные без раскрытия
-- отдельных платежных операций.

CREATE OR REPLACE VIEW olist.view_order_payments_total AS
SELECT
    order_id,
    SUM(payment_value) AS paid_total
FROM olist.order_payments
GROUP BY order_id;


--- 2. Представление покупателей с хешированными идентификаторами

-- Ограничивает доступ аналитика к персональным данным покупателей.

CREATE OR REPLACE VIEW olist.view_customers_anonymized AS
SELECT
    encode(sha256(convert_to(c.customer_id::text, 'UTF8')), 'hex')
        AS customer_id_hash,
    encode(sha256(convert_to(c.customer_unique_id::text, 'UTF8')), 'hex')
        AS customer_unique_id_hash,
    z.city,
    z.state
FROM olist.customers c
JOIN olist.zip_codes z
    ON c.zip_prefix = z.zip_prefix;

COMMIT;
