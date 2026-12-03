--
-- Query 1: Which shipping modes generate strong profit while maintaining a low average shipping delay?
--
USE datacodb;

WITH order_profit AS (
    SELECT
        o.order_id,
        REPLACE(TRIM(o.shipping_mode), CHAR(13), '') AS shipping_mode,
        o.days_for_shipping_real,
        o.days_for_shipment_scheduled,
        SUM(oi.reported_profit) AS order_profit
    FROM orders AS o
    JOIN order_items AS oi
        ON o.order_id = oi.order_id
    WHERE REPLACE(TRIM(o.delivery_status), CHAR(13), '')
          <> 'Shipping canceled'
    GROUP BY
        o.order_id,
        REPLACE(TRIM(o.shipping_mode), CHAR(13), ''),
        o.days_for_shipping_real,
        o.days_for_shipment_scheduled
),
shipping_summary AS (
    SELECT
        shipping_mode,
        SUM(order_profit) AS total_profit,
        AVG(
            days_for_shipping_real
            - days_for_shipment_scheduled
        ) AS average_delay_days,
        COUNT(*) AS total_orders
    FROM order_profit
    GROUP BY shipping_mode
    HAVING AVG(
        days_for_shipping_real
        - days_for_shipment_scheduled
    ) <= 1
),
profit_benchmark AS (
    SELECT
        shipping_mode,
        total_profit,
        average_delay_days,
        total_orders,
        AVG(total_profit) OVER () AS average_profit
    FROM shipping_summary
)
SELECT
    shipping_mode,
    ROUND(total_profit, 2) AS total_profit,
    ROUND(average_delay_days, 2) AS average_delay_days,
    total_orders
FROM profit_benchmark
WHERE total_profit > average_profit
ORDER BY total_profit DESC;
 
 
--
-- Query 2: Within each market, which products fall into the top or bottom 10% of profit margin after accounting for discounts?
--

USE datacodb;

WITH product_margins AS (
    SELECT
        TRIM(o.market) AS market,
        p.product_id,
        p.product_name,

        100 * SUM(oi.reported_profit)
        / NULLIF(
            SUM(
                (p.product_price * oi.order_item_quantity)
                - oi.order_item_discount
            ),
            0
        ) AS profit_margin

    FROM orders AS o
    JOIN order_items AS oi
        ON o.order_id = oi.order_id
    JOIN products AS p
        ON oi.product_id = p.product_id

    WHERE REPLACE(TRIM(o.delivery_status), CHAR(13), '')
          <> 'Shipping canceled'

    GROUP BY
        TRIM(o.market),
        p.product_id,
        p.product_name
),

ranked_products AS (
    SELECT
        market,
        product_id,
        product_name,
        profit_margin,

        NTILE(10) OVER (
            PARTITION BY market
            ORDER BY profit_margin DESC
        ) AS profit_decile

    FROM product_margins
)

SELECT
    market,
    product_id,
    product_name,
    ROUND(profit_margin, 2) AS profit_margin,

    CASE
        WHEN profit_decile = 1 THEN 'Top 10%'
        WHEN profit_decile = 10 THEN 'Bottom 10%'
    END AS profitability_group

FROM ranked_products

WHERE profit_decile IN (1, 10)

ORDER BY
    market,
    profit_decile,
    profit_margin DESC;
   
   --
   -- Query 3: Within each market, which product categories have the highest profit margin, and how does each category compare with the average profit margin of that market?
   --
USE datacodb;

SELECT
    market,
    category_id,
    category_name,
    ROUND(profit_margin, 2) AS profit_margin,
    ROUND(market_average_margin, 2) AS market_average_margin,
    ROUND(
        profit_margin - market_average_margin,
        2
    ) AS difference_from_market_average,
    category_rank
FROM (
    SELECT
        market,
        category_id,
        category_name,
        profit_margin,

        RANK() OVER (
            PARTITION BY market
            ORDER BY profit_margin DESC
        ) AS category_rank,

        AVG(profit_margin) OVER (
            PARTITION BY market
        ) AS market_average_margin

    FROM (
        SELECT
            TRIM(o.market) AS market,
            c.category_id,
            c.category_name,

            100 * SUM(oi.reported_profit)
            / NULLIF(
                SUM(
                    (p.product_price * oi.order_item_quantity)
                    - oi.order_item_discount
                ),
                0
            ) AS profit_margin

        FROM orders AS o
        JOIN order_items AS oi
            ON o.order_id = oi.order_id
        JOIN products AS p
            ON oi.product_id = p.product_id
        JOIN categories AS c
            ON p.category_id = c.category_id

        WHERE REPLACE(TRIM(o.delivery_status), CHAR(13), '')
              <> 'Shipping canceled'

        GROUP BY
            TRIM(o.market),
            c.category_id,
            c.category_name
    ) AS category_margins
) AS ranked_categories

ORDER BY
    market,
    category_rank,
    profit_margin DESC;