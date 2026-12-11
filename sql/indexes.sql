SET search_path TO olist;

-- № 1. Последняя дата для отсчёта года.
CREATE INDEX idx_orders_purchase_date ON orders (purchase_timestamp);
-- № 2. Суммы по заказу можно считать по ключу и значениям из индекса.
CREATE INDEX idx_payments_order_value ON order_payments (order_id) INCLUDE (payment_value);
-- № 3, 4, 6. Для доставленных заказов храним ключ соединения и дату.
CREATE INDEX idx_delivered_orders ON orders (order_id) INCLUDE (purchase_timestamp)
WHERE status='delivered';
-- № 6. Позиции упорядочены по продавцу и заказу, цена доступна в индексе.
CREATE INDEX idx_items_seller_order ON order_items (seller_id, order_id) INCLUDE (price);
