-- ==========================================================================
-- Who are the top 10 customers by purchase amount within each customer city?
-- ==========================================================================

USE supplychain_project;

WITH customer_purchases AS (
	SELECT c.CustomerId,c.CustomerName,c.CustomerCity,
			SUM(oi.Quantity * p.ProductPrice) AS item_total
    FROM customers c
    JOIN orders O 
		ON c.CustomerId = o.CustomerId
	JOIN order_items oi
			ON o.OrderId = oi.OrderId
	JOIN products AS p
			ON oi.ProductCardId = p.ProductCardId
	GROUP BY c.CustomerCity,c.CustomerId,c.CustomerName
    ),
    customer_ranks AS (
      SELECT CustomerCity,CustomerId,CustomerName,item_total,
      ROW_NUMBER() OVER (
           PARTITION BY CustomerCity
           ORDER BY item_total DESC,CustomerId ASC
      ) AS city_rank
      FROM customer_purchases
    )
    SELECT CustomerCity,CustomerId,CustomerName,ROUND(item_total,2) AS total_purchase,
    city_rank
    FROM customer_ranks
    WHERE city_rank <=10
    ORDER BY CustomerCity,city_rank;
    
-- ========================================================================================
-- Purchase variety: How many product categories do customers buy from on average in each segment? -- derived table (non-correlated subquery)
-- ===========================================================================================
   SELECT CustomerSegment,ROUND(AVG(purchased_categories), 2) AS average_categories_per_customer
   FROM (
   SELECT c.CustomerId,c.CustomerSegment,COUNT(DISTINCT p.CategoryId) AS purchased_categories
    FROM customers c
    JOIN orders o
		ON c.CustomerId = o.CustomerId
	JOIN order_items oi
		ON o.OrderId = oi.OrderId
	JOIN Products p
		ON oi.ProductCardId = p.ProductCardId
	GROUP BY c.CustomerId,c.CustomerSegment )AS customer_categories
    GROUP BY CustomerSegment
    ORDER BY AVG(purchased_categories)DESC;
  
  
-- =============================== -------

SELECT
    CASE
        WHEN DiscountRate < 0.05 THEN '0–5%'
        WHEN DiscountRate < 0.10 THEN '5–10%'
        WHEN DiscountRate < 0.15 THEN '10–15%'
        ELSE '15%+'
    END                 AS DiscountBand,
    COUNT(*)            AS LineItems,
    ROUND(AVG(Quantity), 2)   AS AvgQuantity,
    ROUND(AVG(ReportedProfit), 2)   AS AvgProfitPerLine,
    ROUND(100 * SUM(ReportedProfit < 0) / COUNT(*), 2) AS PctLossMaking
FROM order_items
GROUP BY DiscountBand
ORDER BY MIN(DiscountRate);