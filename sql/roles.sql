--- Этап 5. Роли и права доступа (DCL) в базе данных Olist.

-- Выполняется после schema.sql, seed.sql, views.sql, queries.sql и triggers_functions.sql от имени postgres.
-- Первичная настройка, выполняется один раз.

BEGIN;

--- 5.1. Создание ролей пользователей

-- Создаются пять ролей в соответствии с матрицей доступа:
-- admin_db - администратор базы данных
-- analyst - аналитик
-- support - служба поддержки
-- seller - продавец
-- finance - финансовый специалист

CREATE ROLE admin_db NOLOGIN;
CREATE ROLE analyst NOLOGIN;
CREATE ROLE support NOLOGIN;
CREATE ROLE seller NOLOGIN;
CREATE ROLE finance NOLOGIN;


--- 5.2. Назначение прав доступа

-- Исключаем общий доступ к объектам схемы.

REVOKE ALL ON SCHEMA olist FROM PUBLIC;
REVOKE ALL ON ALL TABLES IN SCHEMA olist FROM PUBLIC;
REVOKE ALL ON ALL SEQUENCES IN SCHEMA olist FROM PUBLIC;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA olist FROM PUBLIC;

-- Назначаем права доступа на схему (USAGE).

GRANT USAGE ON SCHEMA olist
TO admin_db, analyst, support, seller, finance;


---- 1) Роль admin_db (Администратор БД)

-- Имеет право на создание объектов схемы.
-- Имеет доступ к чтению, добавлению, изменению и удалению данных основных таблиц.
-- Журнал аудита доступен только на чтение.
-- Имеет право обновлять материализованное представление.

GRANT CREATE ON SCHEMA olist TO admin_db;

GRANT SELECT, INSERT, UPDATE, DELETE ON
    olist.zip_codes, olist.geolocation_points, olist.customers,
    olist.sellers, olist.product_categories, olist.products,
    olist.orders, olist.order_items, olist.order_payments,
    olist.order_reviews TO admin_db;

GRANT SELECT ON olist.audit_log, olist.view_customers_anonymized,
    olist.view_order_payments_total TO admin_db;

GRANT ALL ON SEQUENCE olist.geolocation_points_point_id_seq
TO admin_db;

GRANT EXECUTE ON FUNCTION olist.get_seller_risk(uuid)
TO admin_db;

-- В PostgreSQL 16 для REFRESH необходимы полномочия владельца MATERIALIZED VIEW

ALTER MATERIALIZED VIEW olist.mv_seller_showcase
OWNER TO admin_db;


---- 2) Роль analyst (Аналитик)

-- Имеет право только на чтение разрешённых данных
-- Доступ к персональным данным и коммерческой тайне ограничен
-- Получает хешированные идентификаторы покупателей, агрегированные суммы платежей и аналитическую витрину
-- Добавление, изменение и удаление данных запрещено

GRANT SELECT ON olist.order_items, olist.products,
    olist.product_categories, olist.sellers TO analyst;

-- Ограничиваем доступ к точным координата в соответствии с требованиями защиты данных.

GRANT SELECT (zip_prefix, city, state)
ON olist.zip_codes TO analyst;

GRANT SELECT (point_id, zip_prefix)
ON olist.geolocation_points TO analyst;

-- Предоставляем доступ только к разрешённым атрибутам заказов

GRANT SELECT (order_id, status, purchase_timestamp, approved_at,
    delivered_carrier_date, delivered_customer_date,
    estimated_delivery_date)
    ON olist.orders TO analyst;

-- Исключаем доступ к текстам отзывов покупателей

GRANT SELECT (order_id, review_score)
ON olist.order_reviews TO analyst;

-- Доступ к представлениям и материализованной витрине

GRANT SELECT ON olist.view_customers_anonymized,
    olist.view_order_payments_total,
    olist.mv_seller_showcase TO analyst;

GRANT EXECUTE ON FUNCTION olist.get_seller_risk(uuid)
TO analyst;


--- 3) Роль support (Служба поддержки)

-- Имеет доступ к данным покупателей, заказов и товаров для обработки обращений и консультирования
-- Может просматривать общую сумму платежей по заказу
-- Может изменять только статус заказа
-- Изменение остальных полей, добавление и удаление записей запрещено.

GRANT SELECT ON olist.customers, olist.orders, olist.order_items,
    olist.order_reviews, olist.products, olist.product_categories,
    olist.sellers, olist.zip_codes,
    olist.view_order_payments_total TO support;

GRANT UPDATE (status) ON olist.orders TO support;


--- 4) Роль seller (Продавец)

-- Имеет доступ только к собственным продажам, товарам, заказам и оценкам покупателей через представления
-- Доступ к данным других продавцов запрещён
-- Добавление, изменение и удаление данных запрещено

-- Индивидуальная роль продавца называется seller_<seller_id> и наследует права групповой роли seller
-- current_user определяет активную роль продавца
-- security_barrier обеспечивает дополнительную защиту условий фильтрации данных

-- Представление собственных позиций заказов продавца.

CREATE OR REPLACE VIEW olist.view_my_order_items
WITH (security_barrier = true) AS
SELECT oi.*
FROM olist.order_items oi
WHERE current_user::text = 'seller_' || oi.seller_id::text;

-- Представление собственных заказов продавца

CREATE OR REPLACE VIEW olist.view_my_orders
WITH (security_barrier = true) AS
SELECT o.order_id, o.status, o.purchase_timestamp, o.approved_at,
       o.delivered_carrier_date, o.delivered_customer_date,
       o.estimated_delivery_date
FROM olist.orders o
WHERE EXISTS (
    SELECT 1 FROM olist.order_items oi
    WHERE oi.order_id = o.order_id
      AND current_user::text = 'seller_' || oi.seller_id::text
);

-- Представление товаров, связанных с собственными продажами

CREATE OR REPLACE VIEW olist.view_my_products
WITH (security_barrier = true) AS
SELECT p.*
FROM olist.products p
WHERE EXISTS (
    SELECT 1 FROM olist.order_items oi
    WHERE oi.product_id = p.product_id
      AND current_user::text = 'seller_' || oi.seller_id::text
);

-- Представление оценок покупателей по собственным заказам

CREATE OR REPLACE VIEW olist.view_my_reviews
WITH (security_barrier = true) AS
SELECT r.order_id, r.review_score
FROM olist.order_reviews r
WHERE EXISTS (
    SELECT 1 FROM olist.order_items oi
    WHERE oi.order_id = r.order_id
      AND current_user::text = 'seller_' || oi.seller_id::text
);

-- Представление собственной записи продавца

CREATE OR REPLACE VIEW olist.view_my_seller
WITH (security_barrier = true) AS
SELECT s.seller_id, s.zip_prefix
FROM olist.sellers s
WHERE current_user::text = 'seller_' || s.seller_id::text;

-- Назначаем права на представления и открытые справочники

GRANT SELECT ON olist.view_my_order_items, olist.view_my_orders,
    olist.view_my_products, olist.view_my_reviews,
    olist.view_my_seller,
    olist.product_categories, olist.zip_codes TO seller;

-- Прямой доступ к таблицам order_items, products, orders и sellers не предоставляется.


--- 5) Роль finance (Финансовый специалист)

-- Имеет право просматривать, добавлять и изменять платежи
-- Имеет доступ к отдельным атрибутам заказов для проверки финансовых операций
-- Удаление платежей запрещено для сохранения истории финансовых операций
-- Все изменения платежей фиксируются в журнале аудита

GRANT SELECT, INSERT, UPDATE
ON olist.order_payments TO finance;

GRANT SELECT (order_id, status)
ON olist.orders TO finance;

GRANT SELECT (order_id, price, freight_value)
ON olist.order_items TO finance;

REVOKE DELETE ON olist.order_payments FROM finance;

COMMIT;


--- 5.3. Демонстрация запрещённых операций (краткое описание действий - полный отчет находится в пояснительной записке)

-- Проверка прав доступа выполняется отдельно с помощью SET ROLE.
-- Проверяются разрешённые и запрещённые операции каждой роли.
-- Проверяется ограничение доступа к персональным данным, коммерческой тайне и журналу аудита.
-- Проверяется изоляция данных продавцов
-- Результаты проверок представлены на скриншотах и включаются в пояснительную записку.