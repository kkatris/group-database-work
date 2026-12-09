--- Этап 4. Серверный код (функции, процедуры, триггеры) базы данных Olist.
-- Выполняется после schema.sql, seed.sql, views.sql и queries.sql от имени postgres.
BEGIN;
---  4.1. Функция на PL/pgSQL - Уровень риска продавца по средним оценкам доставленных заказов 

--Принимает идентификатор продавца
--Рассчитывает уровень риска продавца (HIGH/MEDIUM/LOW) на основе средней оценки покупателей по доставленным заказам. При отсутствии оценок присваивает уровень NO_DATA.
--Возвращает строку с уровнем риска.

CREATE OR REPLACE FUNCTION olist.get_seller_risk(p_seller_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
AS $$
DECLARE
    v_avg_score NUMERIC;
BEGIN
    SELECT AVG(r.score) INTO v_avg_score
    FROM (
        SELECT DISTINCT oi.order_id
        FROM olist.order_items oi
        JOIN olist.orders o ON o.order_id = oi.order_id
        WHERE oi.seller_id = p_seller_id
          AND o.status = 'delivered'
    ) so
    JOIN (
        SELECT order_id, AVG(review_score) AS score
        FROM olist.order_reviews
        GROUP BY order_id
    ) r ON r.order_id = so.order_id;

    IF v_avg_score IS NULL THEN
        RETURN 'NO_DATA';
    ELSIF v_avg_score < 3 THEN
        RETURN 'HIGH';
    ELSIF v_avg_score < 4 THEN
        RETURN 'MEDIUM';
    ELSE
        RETURN 'LOW';
    END IF;
END;
$$;

---  4.2. Триггер BEFORE INSERT OR UPDATE на таблицу orders. Запрещаем новые доставленные заказы без даты доставки 
-- Проверяет, что при установке статуса заказа delivered (доставлен) указана дата фактической доставки покупателю
-- В случае нарушения выбрасывает исключение с понятным сообщением.
-- Исторические записи не меняем, разрешаем обновление другмх полей
CREATE OR REPLACE FUNCTION olist.check_order_delivery()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'UPDATE' THEN
        IF NEW.status IS NOT DISTINCT FROM OLD.status
           AND NEW.delivered_customer_date IS NOT DISTINCT FROM OLD.delivered_customer_date THEN
            RETURN NEW;
        END IF;
    END IF;

    IF NEW.status = 'delivered' AND NEW.delivered_customer_date IS NULL THEN
        RAISE EXCEPTION 'Нельзя установить статус delivered без даты доставки';
    END IF;
    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_check_order_delivery
BEFORE INSERT OR UPDATE ON olist.orders
FOR EACH ROW EXECUTE FUNCTION olist.check_order_delivery();

--- 4.3. Триггер аудита (журналирования)
-- При INSERT, UPDATE, DELETE записывает в таблицу audit_log 
-- кто и когда выполнил операцию, какая таблица была изменена, тип операции, старые и новые данные (в формате JSONB)
CREATE TABLE IF NOT EXISTS olist.audit_log (
    audit_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    changed_at TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp(),
    changed_by TEXT NOT NULL,
    table_name TEXT NOT NULL,
    operation TEXT NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
    old_data JSONB,
    new_data JSONB
);


-- Журнал заполняется от имени владельца функции, а не обычного пользователя. Это позволяет не выдавать пользователям прямое право INSERT в audit_log

CREATE OR REPLACE FUNCTION olist.log_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, pg_temp
AS $$
DECLARE
    v_role TEXT;
BEGIN
    -- При SET ROLE записываем выбранную роль, иначе имя пользователя сеанса.
    v_role := COALESCE(NULLIF(current_setting('role', true), 'none'), session_user::text);

    IF TG_OP = 'INSERT' THEN
        INSERT INTO olist.audit_log (changed_by, table_name, operation, new_data)
        VALUES (v_role, TG_TABLE_NAME, TG_OP, to_jsonb(NEW));
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO olist.audit_log (changed_by, table_name, operation, old_data, new_data)
        VALUES (v_role, TG_TABLE_NAME, TG_OP, to_jsonb(OLD), to_jsonb(NEW));
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO olist.audit_log (changed_by, table_name, operation, old_data)
        VALUES (v_role, TG_TABLE_NAME, TG_OP, to_jsonb(OLD));
    END IF;
    RETURN NULL; -- Для AFTER-триггера возвращаемое значение не используется.
END;
$$;

-- Один обработчик аудита применяется к каждой конфиденциальной таблице.
CREATE OR REPLACE TRIGGER trg_audit_customers
AFTER INSERT OR UPDATE OR DELETE ON olist.customers
FOR EACH ROW EXECUTE FUNCTION olist.log_changes();

CREATE OR REPLACE TRIGGER trg_audit_order_reviews
AFTER INSERT OR UPDATE OR DELETE ON olist.order_reviews
FOR EACH ROW EXECUTE FUNCTION olist.log_changes();

CREATE OR REPLACE TRIGGER trg_audit_order_items
AFTER INSERT OR UPDATE OR DELETE ON olist.order_items
FOR EACH ROW EXECUTE FUNCTION olist.log_changes();

CREATE OR REPLACE TRIGGER trg_audit_order_payments
AFTER INSERT OR UPDATE OR DELETE ON olist.order_payments
FOR EACH ROW EXECUTE FUNCTION olist.log_changes();

CREATE OR REPLACE TRIGGER trg_audit_sellers
AFTER INSERT OR UPDATE OR DELETE ON olist.sellers
FOR EACH ROW EXECUTE FUNCTION olist.log_changes();

CREATE OR REPLACE TRIGGER trg_audit_orders
AFTER INSERT OR UPDATE OR DELETE ON olist.orders
FOR EACH ROW EXECUTE FUNCTION olist.log_changes();

-- Не предоставляем PUBLIC права на журнал и обработчик аудита.
-- Права конкретных ролей будут настроены в roles.sql
REVOKE ALL ON olist.audit_log FROM PUBLIC;
REVOKE ALL ON FUNCTION olist.log_changes() FROM PUBLIC;

COMMIT;

-----4.4 SQL запросы, показывающие подробную статистику по использованию таблицю 
-- Для статистики запросов нужно добавить pg_stat_statements в shared_preload_libraries, перезапустить postgreSQL и выполнить:
CREATE EXTENSION IF NOT EXISTS pg_stat_statements
WITH SCHEMA public;

-- Самые частые запросы текущей базы:
SELECT query, calls, total_exec_time, mean_exec_time
FROM public.pg_stat_statements
WHERE dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
ORDER BY calls DESC LIMIT 10;

-- Самые ресурсоёмкие запросы по суммарному времени выполнения:
SELECT query, calls, total_exec_time, mean_exec_time, shared_blks_read
FROM public.pg_stat_statements
WHERE dbid = (SELECT oid FROM pg_database WHERE datname = current_database())
ORDER BY total_exec_time DESC LIMIT 10;

-- Использование индексов:
SELECT relname AS table_name, indexrelname AS index_name,
       idx_scan, idx_tup_read, idx_tup_fetch
FROM pg_stat_user_indexes
WHERE schemaname = 'olist'
ORDER BY idx_scan DESC;

-- Размер таблиц, индексов и полный размер:
SELECT relname AS table_name,
       pg_size_pretty(pg_table_size(relid)) AS table_size,
       pg_size_pretty(pg_indexes_size(relid)) AS indexes_size,
       pg_size_pretty(pg_total_relation_size(relid)) AS total_size
FROM pg_stat_user_tables
WHERE schemaname = 'olist'
ORDER BY pg_total_relation_size(relid) DESC;
