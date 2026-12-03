USE dataco_db;
CREATE INDEX idx_orders_status_date
ON orders (order_status, order_date);

SHOW INDEX FROM Orders;