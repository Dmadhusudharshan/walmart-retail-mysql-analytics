-- =============================================
-- Walmart Products Database Aggregates_kpi
-- =============================================
 
USE walmart_db;
 
 
-- --------------------------------
-- 1. Aggregation tables
-- --------------------------------
 
-- Per top level category
CREATE TABLE IF NOT EXISTS agg_category_summary (
    root_category_name  VARCHAR(100) PRIMARY KEY,
    product_count       INT NOT NULL,
    brand_count         INT NOT NULL,
    avg_price           DECIMAL(10,2) NOT NULL,
    min_price           DECIMAL(10,2) NOT NULL,
    max_price           DECIMAL(10,2) NOT NULL,
    avg_rating          DECIMAL(3,2) NOT NULL,
    total_reviews       INT NOT NULL,
    products_on_sale    INT NOT NULL,
    avg_discount_pct    DECIMAL(5,2) NOT NULL,
    refreshed_at        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);
 
-- Per brand
CREATE TABLE IF NOT EXISTS agg_brand_summary (
    brand_id            INT UNSIGNED PRIMARY KEY,
    brand_name          VARCHAR(150) NOT NULL,
    product_count       INT NOT NULL,
    avg_price           DECIMAL(10,2) NOT NULL,
    avg_rating          DECIMAL(3,2) NOT NULL,
    total_reviews       INT NOT NULL,
    avg_discount_pct    DECIMAL(5,2) NOT NULL,
    refreshed_at        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
 
    INDEX idx_agg_brand_name (brand_name)
);
 
-- Per snapshot date (data was collected on 2 days)
CREATE TABLE IF NOT EXISTS agg_snapshot_summary (
    snapshot_date       DATE PRIMARY KEY,
    product_count       INT NOT NULL,
    avg_price           DECIMAL(10,2) NOT NULL,
    avg_rating          DECIMAL(3,2) NOT NULL,
    total_reviews       INT NOT NULL,
    products_on_sale    INT NOT NULL,
    refreshed_at        DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);
 
 
-- --------------------------------
-- 2. Refresh procedure
-- --------------------------------
DROP PROCEDURE IF EXISTS sp_refresh_aggregates;
 
DELIMITER $$
CREATE PROCEDURE sp_refresh_aggregates()
BEGIN
    TRUNCATE TABLE agg_category_summary;
    TRUNCATE TABLE agg_brand_summary;
    TRUNCATE TABLE agg_snapshot_summary;
 
    INSERT INTO agg_category_summary
        (root_category_name, product_count, brand_count, avg_price, min_price, max_price,
         avg_rating, total_reviews, products_on_sale, avg_discount_pct)
    SELECT root_category_name,
           COUNT(*),
           COUNT(DISTINCT brand_name),
           ROUND(AVG(final_price), 2),
           MIN(final_price),
           MAX(final_price),
           ROUND(AVG(rating), 2),
           SUM(review_count),
           SUM(discount_amount > 0),
           ROUND(AVG(discount_pct), 2)
    FROM vw_product_details
    GROUP BY root_category_name;
 
    INSERT INTO agg_brand_summary
        (brand_id, brand_name, product_count, avg_price, avg_rating, total_reviews, avg_discount_pct)
    SELECT b.brand_id,
           b.brand_name,
           COUNT(*),
           ROUND(AVG(p.final_price), 2),
           ROUND(AVG(p.rating), 2),
           SUM(p.review_count),
           ROUND(AVG(p.discount_amount / p.initial_price * 100), 2)
    FROM products p
    JOIN dim_brand b ON b.brand_id = p.brand_id
    GROUP BY b.brand_id, b.brand_name;
 
    INSERT INTO agg_snapshot_summary
        (snapshot_date, product_count, avg_price, avg_rating, total_reviews, products_on_sale)
    SELECT snapshot_date,
           COUNT(*),
           ROUND(AVG(final_price), 2),
           ROUND(AVG(rating), 2),
           SUM(review_count),
           SUM(discount_amount > 0)
    FROM products
    GROUP BY snapshot_date;
 
    -- Row counts after refresh
    SELECT 'agg_category_summary' AS table_name, COUNT(*) AS row_count FROM agg_category_summary
    UNION ALL SELECT 'agg_brand_summary',    COUNT(*) FROM agg_brand_summary
    UNION ALL SELECT 'agg_snapshot_summary', COUNT(*) FROM agg_snapshot_summary;
END$$
DELIMITER ;
 
-- Fills the tables
CALL sp_refresh_aggregates();
 
 
-- --------------------------------
-- 3. KPI queries
-- --------------------------------
 
-- KPI 1: Overall store KPIs
SELECT total_products, total_brands, total_sellers, avg_price,
       avg_rating, weighted_avg_rating, total_reviews, pct_on_sale
FROM vw_kpi_summary;
 
-- KPI 2: Share of products and reviews per category (%)
SELECT root_category_name,
       product_count,
       ROUND(product_count * 100 / (SELECT SUM(product_count) FROM agg_category_summary), 2) AS pct_of_products,
       total_reviews,
       ROUND(total_reviews * 100 / (SELECT SUM(total_reviews) FROM agg_category_summary), 2) AS pct_of_reviews
FROM agg_category_summary
ORDER BY product_count DESC;
 
-- KPI 3: Discount penetration: % of products on sale per category
SELECT root_category_name,
       products_on_sale,
       product_count,
       ROUND(products_on_sale * 100 / product_count, 2) AS pct_on_sale,
       avg_discount_pct
FROM agg_category_summary
ORDER BY pct_on_sale DESC;
 
-- KPI 4: Top 10 brands by customer reviews (popularity)
SELECT brand_name, product_count, total_reviews, avg_rating
FROM agg_brand_summary
ORDER BY total_reviews DESC
LIMIT 10;
 
-- KPI 5: Best brand in each category (most reviews)
SELECT root_category_name, brand_name, total_reviews
FROM (
    SELECT root_category_name,
           brand_name,
           SUM(review_count) AS total_reviews,
           RANK() OVER (PARTITION BY root_category_name ORDER BY SUM(review_count) DESC) AS brand_rank
    FROM vw_product_details
    GROUP BY root_category_name, brand_name
) ranked
WHERE brand_rank = 1
ORDER BY total_reviews DESC;
 
-- KPI 6: avg rating per price band
SELECT price_band, product_count, avg_rating, avg_discount_pct
FROM vw_price_band_summary
ORDER BY price_band;
 
-- KPI 7: Delivery, pickup and free returns availability (%)
SELECT ROUND(SUM(available_for_delivery) * 100 / COUNT(*), 2) AS pct_delivery,
       ROUND(SUM(available_for_pickup) * 100 / COUNT(*), 2) AS pct_pickup,
       ROUND(SUM(return_days IS NOT NULL) * 100 / COUNT(*), 2) AS pct_free_returns
FROM products;
 
-- KPI 8: Best seller share per category
SELECT d.root_category_name,
       COUNT(*) AS products,
       SUM(t.product_id IS NOT NULL) AS best_sellers,
       ROUND(SUM(t.product_id IS NOT NULL) * 100 / COUNT(*), 2) AS pct_best_sellers
FROM vw_product_details d
LEFT JOIN product_tag t ON t.product_id = d.product_id AND t.tag_name = 'Best seller'
GROUP BY d.root_category_name
ORDER BY best_sellers DESC;
 
-- KPI 9: What customers talk about most
SELECT review_tag, products_mentioned, total_mentions
FROM vw_review_topic_summary
ORDER BY total_mentions DESC
LIMIT 10;
 
-- KPI 10: Price and rating by snapshot date
SELECT * FROM agg_snapshot_summary ORDER BY snapshot_date;






          /* ------ SECURITY ROLES ------ */


-- =============================================
-- Walmart Products Database security_roles
-- =============================================
 
USE walmart_db;
 
-- ---------------------------
-- 1. Roles
-- ---------------------------
CREATE ROLE IF NOT EXISTS 'walmart_reader', 'walmart_etl';
 
 
-- -------------------------------------
-- 2. walmart_reader
-- -------------------------------------
 
-- Views
GRANT SELECT ON walmart_db.vw_category_path TO 'walmart_reader';
GRANT SELECT ON walmart_db.vw_product_details TO 'walmart_reader';
GRANT SELECT ON walmart_db.vw_kpi_summary TO 'walmart_reader';
GRANT SELECT ON walmart_db.vw_brand_performance TO 'walmart_reader';
GRANT SELECT ON walmart_db.vw_category_performance TO 'walmart_reader';
GRANT SELECT ON walmart_db.vw_price_band_summary TO 'walmart_reader';
GRANT SELECT ON walmart_db.vw_seller_performance TO 'walmart_reader';
GRANT SELECT ON walmart_db.vw_rating_distribution TO 'walmart_reader';
GRANT SELECT ON walmart_db.vw_tag_summary TO 'walmart_reader';
GRANT SELECT ON walmart_db.vw_review_topic_summary TO 'walmart_reader';
 
-- Aggregation tables
GRANT SELECT ON walmart_db.agg_category_summary TO 'walmart_reader';
GRANT SELECT ON walmart_db.agg_brand_summary TO 'walmart_reader';
GRANT SELECT ON walmart_db.agg_snapshot_summary TO 'walmart_reader';
 
-- Reporting procedures
GRANT EXECUTE ON PROCEDURE walmart_db.sp_get_product_details TO 'walmart_reader';
GRANT EXECUTE ON PROCEDURE walmart_db.sp_search_products TO 'walmart_reader';
GRANT EXECUTE ON PROCEDURE walmart_db.sp_top_rated_products TO 'walmart_reader';
GRANT EXECUTE ON PROCEDURE walmart_db.sp_brand_summary TO 'walmart_reader';
GRANT EXECUTE ON PROCEDURE walmart_db.sp_products_by_tag TO 'walmart_reader';

-- Base tables
GRANT SELECT ON walmart_db.products TO 'walmart_reader';
GRANT SELECT ON walmart_db.dim_brand TO 'walmart_reader';
GRANT SELECT ON walmart_db.dim_seller TO 'walmart_reader';
GRANT SELECT ON walmart_db.dim_category TO 'walmart_reader';
GRANT SELECT ON walmart_db.product_rating_breakdown TO 'walmart_reader';
GRANT SELECT ON walmart_db.product_tag TO 'walmart_reader';
GRANT SELECT ON walmart_db.product_review_tag TO 'walmart_reader';
GRANT SELECT ON walmart_db.product_color TO 'walmart_reader';
GRANT SELECT ON walmart_db.product_size TO 'walmart_reader';


-- ---------------------------
-- 3. walmart_etl
-- ---------------------------
GRANT SELECT, INSERT, UPDATE, DELETE, EXECUTE ON walmart_db.* TO 'walmart_etl';
 
 
-- ---------------------------
-- 4. Users
-- ---------------------------
CREATE USER IF NOT EXISTS 'powerbi_user'@'localhost' IDENTIFIED BY 'PowerBi@Walmart2026';
CREATE USER IF NOT EXISTS 'etl_user'@'localhost' IDENTIFIED BY 'Etl@Walmart2026';
 
GRANT 'walmart_reader' TO 'powerbi_user'@'localhost';
GRANT 'walmart_etl' TO 'etl_user'@'localhost';
 
-- Role is switched on automatically when the user logs in
SET DEFAULT ROLE 'walmart_reader' TO 'powerbi_user'@'localhost';
SET DEFAULT ROLE 'walmart_etl' TO 'etl_user'@'localhost';
 
 
-- ---------------------------
-- Verify
-- ---------------------------
SHOW GRANTS FOR 'powerbi_user'@'localhost' USING 'walmart_reader';
SHOW GRANTS FOR 'etl_user'@'localhost' USING 'walmart_etl';






                /* ------ PERFORMANCE TUNING ------ */


-- =============================================
-- Walmart Products Database performance_tuning
-- =============================================
 
USE walmart_db;

-- ------------------------------------
-- 1. Refresh table
-- ------------------------------------
ANALYZE TABLE products, dim_brand, dim_seller, dim_category,
              product_color, product_size, product_tag, product_rating_breakdown;
 
 
-- ------------------------------------
-- 2. Price filter: index vs no index
-- ------------------------------------
 
-- With index
EXPLAIN
SELECT product_id, product_name, final_price
FROM products
WHERE final_price >= 200;
 
-- ignore the index 
EXPLAIN
SELECT product_id, product_name, final_price
FROM products IGNORE INDEX (idx_products_final_price)
WHERE final_price >= 200;
 
 
-- ----------------------------------------
-- 3. Filter by tag (Best seller slicer)
-- ----------------------------------------
EXPLAIN
SELECT p.product_id, p.product_name, p.rating
FROM product_tag t
JOIN products p ON p.product_id = t.product_id
WHERE t.tag_name = 'Best seller';
 
 
-- --------------------------------------------
-- 4. Joins to lookup tables use primary keys
-- --------------------------------------------
EXPLAIN
SELECT p.product_name, b.brand_name, s.seller_name
FROM products p
JOIN dim_brand  b ON b.brand_id  = p.brand_id
JOIN dim_seller s ON s.seller_id = p.seller_id
WHERE p.rating >= 4.8;
 
 
-- -------------------------------------------------------
-- 5. Average price per category uses the composite index
-- -------------------------------------------------------
EXPLAIN
SELECT category_id, AVG(final_price) AS avg_price
FROM products
GROUP BY category_id;
 
 
-- ----------------------------------------------------
-- 6. Real execution time
-- ----------------------------------------------------
EXPLAIN ANALYZE
SELECT root_category_name, COUNT(*), AVG(final_price)
FROM vw_product_details
GROUP BY root_category_name;
 
-- result from the aggregation table
EXPLAIN ANALYZE
SELECT root_category_name, product_count, avg_price
FROM agg_category_summary;