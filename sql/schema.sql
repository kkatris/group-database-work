--
-- PostgreSQL database dump
--
\restrict q57f8EUf9hKffDyc2bf8ehJygczunfsMmVQoTdeLQ5ccnAvzsDgUmwGftyq9tkf
-- Dumped from database version 16.15 (Debian 16.15-1.pgdg13+2)
-- Dumped by pg_dump version 16.15 (Debian 16.15-1.pgdg13+2)
SET statement_timeout=0;
SET lock_timeout=0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding='UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies=false;
SET xmloption=content;
SET client_min_messages=warning;
SET row_security=off;
-- Name: olist; Type: SCHEMA; Schema: -; Owner: -
CREATE SCHEMA olist;
SET default_tablespace='';
SET default_table_access_method=heap;
-- Name: customers; Type: TABLE; Schema: olist; Owner: -
CREATE TABLE olist.customers (
    customer_id uuid NOT NULL,
    customer_unique_id uuid NOT NULL,
    zip_prefix character(5) NOT NULL,
    customer_city text NOT NULL,
    customer_state character(2) NOT NULL
);
-- Name: geolocation_points; Type: TABLE; Schema: olist; Owner: -
CREATE TABLE olist.geolocation_points (
    point_id bigint NOT NULL,
    zip_prefix character(5) NOT NULL,
    lat numeric NOT NULL,
    lng numeric NOT NULL,
    CONSTRAINT geolocation_points_lat_check CHECK (((lat >= ('-90'::integer)::numeric) AND (lat<=(90)::numeric))),
    CONSTRAINT geolocation_points_lng_check CHECK (((lng >= ('-180'::integer)::numeric) AND (lng<=(180)::numeric)))
);
-- Name: geolocation_points_point_id_seq; Type: SEQUENCE; Schema: olist; Owner: -
ALTER TABLE olist.geolocation_points ALTER COLUMN point_id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME olist.geolocation_points_point_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);
-- Name: order_items; Type: TABLE; Schema: olist; Owner: -
CREATE TABLE olist.order_items (
    order_id uuid NOT NULL,
    order_item_id smallint NOT NULL,
    product_id uuid NOT NULL,
    seller_id uuid NOT NULL,
    shipping_limit_date timestamp without time zone NOT NULL,
    price numeric(10,2) NOT NULL,
    freight_value numeric(10,2) NOT NULL
);
-- Name: order_payments; Type: TABLE; Schema: olist; Owner: -
CREATE TABLE olist.order_payments (
    order_id uuid NOT NULL,
    payment_sequential smallint NOT NULL,
    payment_type text NOT NULL,
    payment_installments smallint NOT NULL,
    payment_value numeric(10,2) NOT NULL
);
-- Name: order_reviews; Type: TABLE; Schema: olist; Owner: -
CREATE TABLE olist.order_reviews (
    review_id uuid NOT NULL,
    order_id uuid NOT NULL,
    review_score smallint NOT NULL,
    comment_title text,
    comment_message text,
    creation_date timestamp without time zone NOT NULL,
    answer_timestamp timestamp without time zone,
    CONSTRAINT order_reviews_review_score_check CHECK (((review_score>=1) AND (review_score<=5)))
);
-- Name: orders; Type: TABLE; Schema: olist; Owner: -
CREATE TABLE olist.orders (
    order_id uuid NOT NULL,
    customer_id uuid NOT NULL,
    status text NOT NULL,
    purchase_timestamp timestamp without time zone NOT NULL,
    approved_at timestamp without time zone,
    delivered_carrier_date timestamp without time zone,
    delivered_customer_date timestamp without time zone,
    estimated_delivery_date timestamp without time zone NOT NULL
);
-- Name: product_categories; Type: TABLE; Schema: olist; Owner: -
CREATE TABLE olist.product_categories (
    category_name text NOT NULL,
    category_name_en text,
    product_category_name character varying(50),
    product_category_name_english character varying(50)
);
-- Name: products; Type: TABLE; Schema: olist; Owner: -
CREATE TABLE olist.products (
    product_id uuid NOT NULL,
    category_name text,
    name_length integer,
    description_length integer,
    photos_qty integer,
    weight_g integer,
    length_cm integer,
    height_cm integer,
    width_cm integer
);
-- Name: sellers; Type: TABLE; Schema: olist; Owner: -
CREATE TABLE olist.sellers (
    seller_id uuid NOT NULL,
    zip_prefix character(5) NOT NULL
);
-- Name: zip_codes; Type: TABLE; Schema: olist; Owner: -
CREATE TABLE olist.zip_codes (
    zip_prefix character(5) NOT NULL,
    city text NOT NULL,
    state character(2) NOT NULL,
    lat numeric,
    lng numeric
);
-- Name: customers customers_pkey; Type: CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.customers
    ADD CONSTRAINT customers_pkey PRIMARY KEY (customer_id);
-- Name: geolocation_points geolocation_points_pkey; Type: CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.geolocation_points
    ADD CONSTRAINT geolocation_points_pkey PRIMARY KEY (point_id);
-- Name: order_items order_items_pkey; Type: CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.order_items
    ADD CONSTRAINT order_items_pkey PRIMARY KEY (order_id, order_item_id);
-- Name: order_payments order_payments_pkey; Type: CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.order_payments
    ADD CONSTRAINT order_payments_pkey PRIMARY KEY (order_id, payment_sequential);
-- Name: order_reviews order_reviews_pkey; Type: CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.order_reviews
    ADD CONSTRAINT order_reviews_pkey PRIMARY KEY (review_id, order_id);
-- Name: orders orders_pkey; Type: CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.orders
    ADD CONSTRAINT orders_pkey PRIMARY KEY (order_id);
-- Name: product_categories product_categories_pkey; Type: CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.product_categories
    ADD CONSTRAINT product_categories_pkey PRIMARY KEY (category_name);
-- Name: products products_pkey; Type: CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.products
    ADD CONSTRAINT products_pkey PRIMARY KEY (product_id);
-- Name: sellers sellers_pkey; Type: CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.sellers
    ADD CONSTRAINT sellers_pkey PRIMARY KEY (seller_id);
-- Name: zip_codes zip_codes_pkey; Type: CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.zip_codes
    ADD CONSTRAINT zip_codes_pkey PRIMARY KEY (zip_prefix);
-- Name: customers fk_customers_zip; Type: FK CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.customers
    ADD CONSTRAINT fk_customers_zip FOREIGN KEY (zip_prefix) REFERENCES olist.zip_codes(zip_prefix);
-- Name: order_items fk_order_items_product; Type: FK CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.order_items
    ADD CONSTRAINT fk_order_items_product FOREIGN KEY (product_id) REFERENCES olist.products(product_id);
-- Name: order_items fk_order_items_seller; Type: FK CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.order_items
    ADD CONSTRAINT fk_order_items_seller FOREIGN KEY (seller_id) REFERENCES olist.sellers(seller_id);
-- Name: orders fk_orders_customer; Type: FK CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.orders
    ADD CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id) REFERENCES olist.customers(customer_id);
-- Name: products fk_products_category; Type: FK CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.products
    ADD CONSTRAINT fk_products_category FOREIGN KEY (category_name) REFERENCES olist.product_categories(category_name);
-- Name: sellers fk_sellers_zip; Type: FK CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.sellers
    ADD CONSTRAINT fk_sellers_zip FOREIGN KEY (zip_prefix) REFERENCES olist.zip_codes(zip_prefix);
-- Name: geolocation_points geolocation_points_zip_prefix_fkey; Type: FK CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.geolocation_points
    ADD CONSTRAINT geolocation_points_zip_prefix_fkey FOREIGN KEY (zip_prefix) REFERENCES olist.zip_codes(zip_prefix);
-- Name: order_items order_items_order_id_fkey; Type: FK CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.order_items
    ADD CONSTRAINT order_items_order_id_fkey FOREIGN KEY (order_id) REFERENCES olist.orders(order_id);
-- Name: order_payments order_payments_order_id_fkey; Type: FK CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.order_payments
    ADD CONSTRAINT order_payments_order_id_fkey FOREIGN KEY (order_id) REFERENCES olist.orders(order_id);
-- Name: order_reviews order_reviews_order_id_fkey; Type: FK CONSTRAINT; Schema: olist; Owner: -
ALTER TABLE ONLY olist.order_reviews
    ADD CONSTRAINT order_reviews_order_id_fkey FOREIGN KEY (order_id) REFERENCES olist.orders(order_id);
-- PostgreSQL database dump complete
\unrestrict q57f8EUf9hKffDyc2bf8ehJygczunfsMmVQoTdeLQ5ccnAvzsDgUmwGftyq9tkf