USE dataco_db;

#Query 5: For each customer segment, what share of customers place more than one order,
-- and how many days do repeat customers take to reorder?
WITH customer_orders AS (SELECT c.customer_segment, c.customer_id, COUNT(o.order_id) AS num_orders
FROM customers c
JOIN orders o
ON c.customer_id = o.customer_id
WHERE order_status NOT IN ('CANCELED', 'SUSPECTED_FRAUD')
GROUP BY c.customer_segment, c.customer_id),

    customer_share AS (SELECT co.customer_segment,
    ROUND(100*(SUM(co.num_orders > 1)/COUNT(co.customer_id)), 2) AS repeat_rate,
    SUM(co.num_orders > 1) AS repeat_customers
    FROM customer_orders co
    GROUP BY co.customer_segment),
    
    customer_next_orders AS (SELECT o.customer_id, o.order_date,
    LEAD(o.order_date) OVER(PARTITION BY o.customer_id ORDER BY o.order_date) AS next_order_date
    FROM orders  o
    WHERE o.order_status NOT IN ('CANCELED', 'SUSPECTED_FRAUD')),
    
    customer_average_days AS (
    SELECT
        customer_id,
        AVG(DATEDIFF(next_order_date, order_date)) AS average_days
    FROM customer_next_orders
    WHERE next_order_date IS NOT NULL
    GROUP BY customer_id
)
SELECT
    co.customer_segment,
    cs.repeat_rate,
    cs.repeat_customers,
    ROUND(AVG(cad.average_days), 2) AS average_days_to_reorder
FROM customer_orders co
JOIN customer_share cs
    ON co.customer_segment = cs.customer_segment
LEFT JOIN customer_average_days cad
    ON co.customer_id = cad.customer_id
GROUP BY
    co.customer_segment,
    cs.repeat_rate,
    cs.repeat_customers
ORDER BY cs.repeat_rate DESC;


#Query6: Which customer segments have above-average-spending customers who have not ordered in over 180 days, 
-- and how much lifetime revenue do they represent?
WITH customer_value AS (
    SELECT
        c.customer_id,
        c.customer_segment,
        SUM(
            p.product_price
            * COALESCE(oi.order_item_quantity, 0)
            * (1 - COALESCE(oi.order_item_discount_rate, 0))
        ) AS lifetime_revenue,
        MAX(o.order_date) AS last_order_date
    FROM customers c
    JOIN orders o
        ON o.customer_id = c.customer_id
    JOIN order_items oi
        ON oi.order_id = o.order_id
    JOIN products p
        ON p.product_card_id = oi.product_card_id
    WHERE o.order_status NOT IN ('CANCELLED', 'SUSPECTED_FRAUD')
    GROUP BY
        c.customer_id,
        c.customer_segment
),
benchmarks AS (
    SELECT
        AVG(lifetime_revenue) AS average_customer_revenue,
        MAX(last_order_date) AS analysis_date
    FROM customer_value
)
SELECT
    cv.customer_segment,
    COUNT(*) AS inactive_high_spending_customers,
    ROUND(SUM(cv.lifetime_revenue), 2) AS historical_lifetime_revenue
FROM customer_value cv
CROSS JOIN benchmarks b
WHERE cv.lifetime_revenue > b.average_customer_revenue
  AND DATEDIFF(b.analysis_date, cv.last_order_date) > 180
GROUP BY cv.customer_segment
ORDER BY historical_lifetime_revenue DESC;


#Query 7:In 2017, which products had the highest order value flagged as suspected fraud
-- within each market?
WITH fraud_product_value AS (
    SELECT
        o.market,
        p.product_card_id,
        p.product_name,
        COUNT(DISTINCT o.order_id) AS flagged_orders,
        SUM(oi.order_item_quantity) AS flagged_units,
        SUM(
            p.product_price
            * oi.order_item_quantity
            * (1 - COALESCE(oi.order_item_discount_rate, 0))
        ) AS flagged_order_value
    FROM orders o
    JOIN order_items oi
        ON oi.order_id = o.order_id
    JOIN products p
        ON p.product_card_id = oi.product_card_id
    WHERE o.order_status = 'SUSPECTED_FRAUD'
      AND o.order_date >= '2017-01-01'
      AND o.order_date < '2018-01-01'
    GROUP BY
        o.market,
        p.product_card_id,
        p.product_name
),
ranked_products AS (
    SELECT
        *,
        DENSE_RANK() OVER (
            PARTITION BY market
            ORDER BY flagged_order_value DESC
        ) AS market_rank
    FROM fraud_product_value
)
SELECT
    market,
    product_card_id,
    product_name,
    flagged_orders,
    flagged_units,
    ROUND(flagged_order_value, 2) AS flagged_order_value,
    market_rank
FROM ranked_products
WHERE market_rank <= 3
ORDER BY market, market_rank, product_card_id;

#Permission to DB to build dashboard
GRANT ALL PRIVILEGES
ON dataco_db.*
TO 'flaskuser'@'localhost';

FLUSH PRIVILEGES;