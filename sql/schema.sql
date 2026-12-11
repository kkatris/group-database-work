-- Создание схемы 
CREATE SCHEMA IF NOT EXISTS olist;
SET search_path TO olist;

-- 1. Справочник почтовых индексов
CREATE TABLE zip_codes (
    zip_prefix CHAR(5) PRIMARY KEY,
    city VARCHAR(64) NOT NULL,
    state CHAR(2) NOT NULL,
    lat NUMERIC(9,6),
    lng NUMERIC(9,6),
    CONSTRAINT chk_zip_format CHECK (zip_prefix ~ '^[0-9]{5}$'),
    CONSTRAINT chk_state_format CHECK (state ~ '^[A-Z]{2}$'),
    CONSTRAINT chk_coords CHECK (
    (lat IS NULL AND lng IS NULL)
    OR
    (lat IS NOT NULL AND lng IS NOT NULL
     AND lat BETWEEN -90 AND 90
     AND lng BETWEEN -180 AND 180)
    )
);

-- 2. Точки геолокации 
CREATE TABLE geolocation_points (
    point_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    zip_prefix CHAR(5) NOT NULL REFERENCES zip_codes(zip_prefix),
    lat NUMERIC(9,6) NOT NULL
    CHECK (lat BETWEEN -90 AND 90),
    lng NUMERIC(9,6) NOT NULL
    CHECK (lng BETWEEN -180 AND 180)
);

-- 3. Покупатели
CREATE TABLE customers (
    customer_id UUID PRIMARY KEY,
    customer_unique_id UUID NOT NULL,
    zip_prefix CHAR(5) NOT NULL REFERENCES zip_codes(zip_prefix)
);

-- 4. Продавцы
CREATE TABLE sellers (
    seller_id UUID PRIMARY KEY,
    zip_prefix CHAR(5) NOT NULL REFERENCES zip_codes(zip_prefix)
);

-- 5. Категории товаров
CREATE TABLE product_categories (
    category_name VARCHAR(64) PRIMARY KEY,
    category_name_en VARCHAR(64) UNIQUE
);

-- 6. Товары
CREATE TABLE products (
    product_id UUID PRIMARY KEY,
    category_name VARCHAR(64) REFERENCES product_categories(category_name),
    name_length SMALLINT CHECK (name_length >= 0),
    description_length INTEGER CHECK (description_length >= 0),
    photos_qty SMALLINT CHECK (photos_qty >= 0),
    weight_g INTEGER CHECK (weight_g >= 0),
    length_cm INTEGER CHECK (length_cm > 0),
    height_cm INTEGER CHECK (height_cm > 0),
    width_cm INTEGER CHECK (width_cm > 0)
);

-- 7. Заказы
CREATE TABLE orders (
    order_id UUID PRIMARY KEY,
    customer_id UUID NOT NULL UNIQUE REFERENCES customers(customer_id),
    status VARCHAR(20) NOT NULL CHECK (
        status IN (
            'created', 'approved', 'invoiced',
            'processing', 'shipped', 'delivered',
            'unavailable', 'canceled'
        )
    ),
    purchase_timestamp TIMESTAMP NOT NULL,
    approved_at TIMESTAMP,
    delivered_carrier_date TIMESTAMP,
    delivered_customer_date TIMESTAMP,
    estimated_delivery_date TIMESTAMP NOT NULL,
    CONSTRAINT chk_dates CHECK (
        approved_at IS NULL OR approved_at >= purchase_timestamp
    ),
    CONSTRAINT chk_delivery_date CHECK (
        delivered_customer_date IS NULL
        OR delivered_customer_date >= purchase_timestamp
    )
);

-- 8. Позиции заказов
CREATE TABLE order_items (
    order_id UUID NOT NULL REFERENCES orders(order_id),
    order_item_id SMALLINT NOT NULL CHECK (order_item_id >= 1),
    product_id UUID NOT NULL REFERENCES products(product_id),
    seller_id UUID NOT NULL REFERENCES sellers(seller_id),
    shipping_limit_date TIMESTAMP NOT NULL,
    price NUMERIC(10,2) NOT NULL CHECK (price > 0),
    freight_value NUMERIC(10,2) NOT NULL CHECK (freight_value >= 0),
    PRIMARY KEY (order_id, order_item_id)
);

-- 9. Платежи по заказам
CREATE TABLE order_payments (
    order_id UUID NOT NULL REFERENCES orders(order_id),
    payment_sequential SMALLINT NOT NULL CHECK (payment_sequential >= 1),
    payment_type VARCHAR(20) NOT NULL CHECK (payment_type IN ('credit_card', 'boleto', 'voucher', 'debit_card', 'not_defined')),
    payment_installments SMALLINT NOT NULL CHECK (payment_installments >= 0),
    payment_value NUMERIC(10,2) NOT NULL CHECK (payment_value >= 0),
    PRIMARY KEY (order_id, payment_sequential)
);

-- 10. Отзывы покупателей
CREATE TABLE order_reviews (
    review_id UUID NOT NULL,
    order_id UUID NOT NULL REFERENCES orders(order_id),
    review_score SMALLINT NOT NULL CHECK (review_score BETWEEN 1 AND 5),
    comment_title VARCHAR(100),
    comment_message TEXT,
    creation_date TIMESTAMP NOT NULL,
    answer_timestamp TIMESTAMP,
    PRIMARY KEY (review_id, order_id),
    CONSTRAINT chk_review_dates CHECK (answer_timestamp IS NULL OR answer_timestamp >= creation_date)
);

-- Индекс для поиска всех заказов конкретного человека (по его реальному ID)
CREATE INDEX idx_customers_unique_id ON customers(customer_unique_id);

-- Индекс для быстрого соединения замеров координат со справочником индексов
CREATE INDEX idx_geolocation_points_zip ON geolocation_points(zip_prefix);

-- Индекс для поиска позиций заказов конкретного продавца
CREATE INDEX idx_order_items_seller_id ON order_items(seller_id);
