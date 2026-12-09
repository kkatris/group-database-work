--- Первоначальная загрузка данных Olist (seed.sql).

-- PostgreSQL 16, база olist_db, пользователь postgres.
-- Выполняется после schema.sql. До queries.sql и triggers_functions.sql
-- Исходные CSV находятся в /data внутри контейнера Docker.
-- Скрипт предназначен для первичной загрузки в пустые таблицы.

--- Начало транзакции и проверка готовности базы данных
BEGIN;
SET LOCAL search_path TO olist, pg_catalog;

-- Проверяем отсутствие пользовательских триггеров перед загрузкой.
-- Первоначальная загрузка выполняется до triggers_functions.sql.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM pg_trigger t
        JOIN pg_class c ON c.oid = t.tgrelid
        JOIN pg_namespace n ON n.oid = c.relnamespace
        WHERE n.nspname = 'olist'
          AND NOT t.tgisinternal
    ) THEN
        RAISE EXCEPTION 'В схеме olist уже созданы триггеры. Загрузка данных должна выполняться до triggers_functions.sql.';
    END IF;
END $$;

-- Проверяем, что данные еще не загружены
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM zip_codes
        UNION ALL SELECT 1 FROM geolocation_points
        UNION ALL SELECT 1 FROM customers
        UNION ALL SELECT 1 FROM sellers
        UNION ALL SELECT 1 FROM product_categories
        UNION ALL SELECT 1 FROM products
        UNION ALL SELECT 1 FROM orders
        UNION ALL SELECT 1 FROM order_items
        UNION ALL SELECT 1 FROM order_payments
        UNION ALL SELECT 1 FROM order_reviews
    ) THEN
        RAISE EXCEPTION 'Таблицы уже содержат данные. Повторная загрузка отменена.';
    END IF;
END $$;

---  Временные таблицы для CSV, требующих преобразования
-- Они автоматически удаляются после COMMIT
CREATE TEMP TABLE raw_geo (zip text, lat double precision, lng double precision, city text, state text) ON COMMIT DROP;
CREATE TEMP TABLE raw_customers (customer_id uuid, customer_unique_id uuid, zip text, city text, state text) ON COMMIT DROP;
CREATE TEMP TABLE raw_sellers (seller_id uuid, zip text, city text, state text) ON COMMIT DROP;
CREATE TEMP TABLE raw_products (product_id uuid, category_name text, name_length numeric, description_length numeric, photos_qty numeric, weight_g numeric, length_cm numeric, height_cm numeric, width_cm numeric) ON COMMIT DROP;
CREATE TEMP TABLE raw_categories (category_name text, category_name_en text) ON COMMIT DROP;

---  Загрузка CSV во временные таблицы
-- HEADER пропускает строку заголовков.
COPY raw_geo FROM '/data/olist_geolocation_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY raw_customers FROM '/data/olist_customers_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY raw_sellers FROM '/data/olist_sellers_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY raw_products FROM '/data/olist_products_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY raw_categories FROM '/data/product_category_name_translation.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');

---  Формирование справочника почтовых индексов
-- lpad восстанавливает ведущие нули до пяти символов.
-- percentile_cont(0.5) вычисляет медиану координат.
-- DISTINCT ON выбирает наиболее частую пару город/штат для каждого индекса.
-- При равной частоте используем алфавитный порядок.
-- Индексы без геолокации берем из покупателей и продавцов, координаты оставляем NULL.
WITH geo AS (
 SELECT lpad(zip,5,'0') AS zip, city, state, lat, lng FROM raw_geo
), coords AS (
 SELECT zip, percentile_cont(0.5) WITHIN GROUP (ORDER BY lat) AS lat,
 percentile_cont(0.5) WITHIN GROUP (ORDER BY lng) AS lng FROM geo GROUP BY zip
), geo_places AS (
 SELECT DISTINCT ON (zip) zip, city, state FROM geo GROUP BY zip, city, state
 ORDER BY zip, count(*) DESC, city, state
), fallback AS (
 SELECT lpad(zip,5,'0') AS zip, city, state FROM raw_customers
 UNION ALL SELECT lpad(zip,5,'0'), city, state FROM raw_sellers
), fallback_places AS (
 SELECT DISTINCT ON (zip) zip, city, state FROM fallback GROUP BY zip, city, state
 ORDER BY zip, count(*) DESC, city, state
)
INSERT INTO zip_codes (zip_prefix,city,state,lat,lng)
SELECT g.zip,g.city,g.state,c.lat,c.lng FROM geo_places g JOIN coords c USING(zip)
UNION ALL SELECT f.zip,f.city,f.state,NULL,NULL FROM fallback_places f
WHERE NOT EXISTS (SELECT 1 FROM geo_places g WHERE g.zip=f.zip);

--- Загрузка географических данных
-- Сохраняем все исходные замеры, включая повторяющиеся.
-- point_id генерируется автоматически.
INSERT INTO geolocation_points (zip_prefix,lat,lng) SELECT lpad(zip,5,'0'),lat,lng FROM raw_geo;

--- Загрузка покупателей и продавцов
-- Город и штат уже хранятся в zip_codes.
INSERT INTO customers (customer_id, customer_unique_id, zip_prefix) SELECT customer_id,customer_unique_id,lpad(zip,5,'0') FROM raw_customers;
INSERT INTO sellers (seller_id, zip_prefix) SELECT seller_id,lpad(zip,5,'0') FROM raw_sellers;

--- Загрузка категорий
-- Сначала переводы, затем категории без перевода.
INSERT INTO product_categories (category_name, category_name_en) SELECT category_name,category_name_en FROM raw_categories;
INSERT INTO product_categories (category_name) SELECT DISTINCT category_name FROM raw_products WHERE category_name IS NOT NULL AND category_name <> '' AND NOT EXISTS (SELECT 1 FROM product_categories c WHERE c.category_name=raw_products.category_name);

--- Загрузка товаров
-- Числа вида 40.0 преобразуем в целочисленные типы.
INSERT INTO products (product_id, category_name, name_length, description_length, photos_qty, weight_g, length_cm, height_cm, width_cm) SELECT product_id,nullif(category_name,''),name_length::smallint,description_length::integer,photos_qty::smallint,weight_g::integer,length_cm::integer,height_cm::integer,width_cm::integer FROM raw_products;

--- Загрузка заказов, позиций заказов, платежей и отзывов
-- Загружаем напрямую из CSV: связанные справочники уже заполнены.
COPY orders (order_id,customer_id,status,purchase_timestamp,approved_at,delivered_carrier_date,delivered_customer_date,estimated_delivery_date) FROM '/data/olist_orders_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY order_items (order_id,order_item_id,product_id,seller_id,shipping_limit_date,price,freight_value) FROM '/data/olist_order_items_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY order_payments (order_id,payment_sequential,payment_type,payment_installments,payment_value) FROM '/data/olist_order_payments_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY order_reviews (review_id,order_id,review_score,comment_title,comment_message,creation_date,answer_timestamp) FROM '/data/olist_order_reviews_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');

--- Проверка общего количества загруженных записей
-- По ТЗ общее количество записей должно быть не менее 1 млн.
-- При нарушении требования загрузка не фиксируется.
DO $$
DECLARE
    total_rows BIGINT;
BEGIN
    SELECT
        (SELECT COUNT(*) FROM olist.customers) +
        (SELECT COUNT(*) FROM olist.geolocation_points) +
        (SELECT COUNT(*) FROM olist.order_items) +
        (SELECT COUNT(*) FROM olist.order_payments) +
        (SELECT COUNT(*) FROM olist.order_reviews) +
        (SELECT COUNT(*) FROM olist.orders) +
        (SELECT COUNT(*) FROM olist.product_categories) +
        (SELECT COUNT(*) FROM olist.products) +
        (SELECT COUNT(*) FROM olist.sellers) +
        (SELECT COUNT(*) FROM olist.zip_codes)
    INTO total_rows;

    IF total_rows < 1000000 THEN
        RAISE EXCEPTION 'Загружено менее 1 млн записей: %', total_rows;
    END IF;

    RAISE NOTICE 'Всего загружено записей: %', total_rows;
END $$;

--- 11. Фиксация загрузки и обновление статистики планировщика
COMMIT;
ANALYZE olist.zip_codes;
ANALYZE olist.geolocation_points;
ANALYZE olist.customers;
ANALYZE olist.sellers;
ANALYZE olist.product_categories;
ANALYZE olist.products;
ANALYZE olist.orders;
ANALYZE olist.order_items;
ANALYZE olist.order_payments;
ANALYZE olist.order_reviews;

--- 12. Итоговое количество записей в каждой таблице

SELECT 'customers' AS table_name, COUNT(*) AS row_count
FROM olist.customers
UNION ALL
SELECT 'geolocation_points', COUNT(*)
FROM olist.geolocation_points
UNION ALL
SELECT 'order_items', COUNT(*)
FROM olist.order_items
UNION ALL
SELECT 'order_payments', COUNT(*)
FROM olist.order_payments
UNION ALL
SELECT 'order_reviews', COUNT(*)
FROM olist.order_reviews
UNION ALL
SELECT 'orders', COUNT(*)
FROM olist.orders
UNION ALL
SELECT 'product_categories', COUNT(*)
FROM olist.product_categories
UNION ALL
SELECT 'products', COUNT(*)
FROM olist.products
UNION ALL
SELECT 'sellers', COUNT(*)
FROM olist.sellers
UNION ALL
SELECT 'zip_codes', COUNT(*)
FROM olist.zip_codes
ORDER BY table_name;
