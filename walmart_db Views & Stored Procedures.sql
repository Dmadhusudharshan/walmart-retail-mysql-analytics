-- =============================================
-- Walmart Products Database views
-- =============================================
 
USE walmart_db;
 
 
-- ----------------------------------
-- 1. vw_category_path
-- ----------------------------------
CREATE OR REPLACE VIEW vw_category_path AS
WITH RECURSIVE category_tree AS (
    SELECT category_id,
           category_name,
           category_level,
           category_name AS root_category_name,
           CAST(category_name AS CHAR(1000) CHARACTER SET utf8mb4) COLLATE utf8mb4_unicode_ci AS category_path
    FROM dim_category
    WHERE parent_category_id IS NULL
 
    UNION ALL
 
    SELECT d.category_id,
           d.category_name,
           d.category_level,
           t.root_category_name,
           CONCAT(t.category_path, ' > ', d.category_name)
    FROM dim_category d
    JOIN category_tree t ON d.parent_category_id = t.category_id
)
SELECT * FROM category_tree;
 
 
-- ----------------------------------
-- 2. vw_product_details
-- ----------------------------------
CREATE OR REPLACE VIEW vw_product_details AS
SELECT
    p.product_id,
    p.product_name,
    b.brand_name,
    s.seller_name,
    c.root_category_name,
    c.category_name,
    c.category_path,
    p.final_price,
    p.initial_price,
    p.discount_amount,
    ROUND(p.discount_amount / p.initial_price * 100, 2) AS discount_pct,
    IF(p.discount_amount > 0, 'On Sale', 'Regular Price') AS sale_status,
    CASE WHEN p.final_price < 10  THEN '1. Under $10'
         WHEN p.final_price < 25  THEN '2. $10 - $25'
         WHEN p.final_price < 50  THEN '3. $25 - $50'
         WHEN p.final_price < 100 THEN '4. $50 - $100'
         ELSE '5. $100 and above' END AS price_band,
    p.rating,
    p.review_count,
    IF(p.available_for_delivery = 1, 'Yes', 'No') AS delivery_available,
    IF(p.available_for_pickup = 1, 'Yes', 'No')   AS pickup_available,
    p.return_days,
    p.main_image,
    p.product_url,
    p.snapshot_date
FROM products p
JOIN dim_brand b ON b.brand_id = p.brand_id
JOIN dim_seller s ON s.seller_id = p.seller_id
JOIN vw_category_path c ON c.category_id = p.category_id;
 
 
-- ----------------------------------
-- 3. vw_kpi_summary
-- ----------------------------------
CREATE OR REPLACE VIEW vw_kpi_summary AS
SELECT
    COUNT(*) AS total_products,
    COUNT(DISTINCT brand_id) AS total_brands,
    COUNT(DISTINCT seller_id) AS total_sellers,
    ROUND(AVG(final_price), 2) AS avg_price,
    ROUND(AVG(rating), 2) AS avg_rating,
    ROUND(SUM(rating * review_count) / SUM(review_count), 2) AS weighted_avg_rating,
    SUM(review_count) AS total_reviews,
    SUM(discount_amount > 0) AS products_on_sale,
    ROUND(SUM(discount_amount > 0) / COUNT(*) * 100, 2) AS pct_on_sale,
    ROUND(SUM(available_for_delivery) / COUNT(*) * 100, 2) AS pct_delivery_available
FROM products;
 
 
-- ----------------------------------
-- 4. vw_brand_performance
-- ----------------------------------
CREATE OR REPLACE VIEW vw_brand_performance AS
SELECT
    b.brand_name,
    COUNT(*) AS product_count,
    ROUND(AVG(p.final_price), 2) AS avg_price,
    ROUND(AVG(p.rating), 2) AS avg_rating,
    SUM(p.review_count) AS total_reviews,
    ROUND(AVG(p.discount_amount / p.initial_price * 100), 2) AS avg_discount_pct
FROM products p
JOIN dim_brand b ON b.brand_id = p.brand_id
GROUP BY b.brand_name;
 
 
-- ----------------------------------
-- 5. vw_category_performance
-- ----------------------------------
CREATE OR REPLACE VIEW vw_category_performance AS
SELECT
    root_category_name,
    COUNT(*) AS product_count,
    COUNT(DISTINCT brand_name) AS brand_count,
    ROUND(AVG(final_price), 2) AS avg_price,
    ROUND(AVG(rating), 2) AS avg_rating,
    SUM(review_count) AS total_reviews,
    ROUND(AVG(discount_pct), 2) AS avg_discount_pct
FROM vw_product_details
GROUP BY root_category_name;
 
 
-- ----------------------------------
-- 6. vw_price_band_summary
-- ----------------------------------
CREATE OR REPLACE VIEW vw_price_band_summary AS
SELECT
    price_band,
    COUNT(*) AS product_count,
    ROUND(AVG(rating), 2) AS avg_rating,
    ROUND(AVG(discount_pct), 2) AS avg_discount_pct,
    SUM(review_count) AS total_reviews
FROM vw_product_details
GROUP BY price_band;
 
 
-- ------------------------------------
-- 7. vw_seller_performance
-- ------------------------------------
CREATE OR REPLACE VIEW vw_seller_performance AS
SELECT
    s.seller_name,
    COUNT(*) AS product_count,
    COUNT(DISTINCT p.brand_id) AS brand_count,
    ROUND(AVG(p.final_price), 2) AS avg_price,
    ROUND(AVG(p.rating), 2) AS avg_rating,
    SUM(p.review_count) AS total_reviews,
    ROUND(SUM(p.available_for_delivery) / COUNT(*) * 100, 2) AS pct_delivery_available
FROM products p
JOIN dim_seller s ON s.seller_id = p.seller_id
GROUP BY s.seller_name;
 
 
-- ------------------------------------
-- 8. vw_rating_distribution
-- ------------------------------------
CREATE OR REPLACE VIEW vw_rating_distribution AS
SELECT
    root_category_name,
    star_rating,
    rating_count,
    ROUND(rating_count * 100 / SUM(rating_count) OVER (PARTITION BY root_category_name), 2) AS pct_of_category
FROM (
    SELECT c.root_category_name,
           r.star_rating,
           SUM(r.rating_count) AS rating_count
    FROM product_rating_breakdown r
    JOIN products p ON p.product_id = r.product_id
    JOIN vw_category_path c ON c.category_id = p.category_id
    GROUP BY c.root_category_name, r.star_rating
) t;
 
 
-- ------------------------------------
-- 9. vw_tag_summary
-- ------------------------------------
CREATE OR REPLACE VIEW vw_tag_summary AS
SELECT
    t.tag_name,
    COUNT(*) AS product_count,
    ROUND(AVG(p.final_price), 2) AS avg_price,
    ROUND(AVG(p.discount_amount / p.initial_price * 100), 2) AS avg_discount_pct,
    ROUND(AVG(p.rating), 2) AS avg_rating,
    SUM(p.review_count) AS total_reviews
FROM product_tag t
JOIN products p ON p.product_id = t.product_id
GROUP BY t.tag_name;
 
 
-- ------------------------------------
-- 10. vw_review_topic_summary
-- ------------------------------------
CREATE OR REPLACE VIEW vw_review_topic_summary AS
SELECT
    rt.review_tag,
    COUNT(*) AS products_mentioned,
    SUM(rt.mention_count) AS total_mentions,
    ROUND(AVG(p.rating), 2) AS avg_rating
FROM product_review_tag rt
JOIN products p ON p.product_id = rt.product_id
GROUP BY rt.review_tag;
 
 
-- ------------------------------------
-- Verify
-- ------------------------------------
SELECT COUNT(*) AS rows_in_view FROM vw_product_details;
SELECT * FROM vw_kpi_summary;
SELECT * FROM vw_category_performance ORDER BY product_count DESC;
SELECT * FROM vw_price_band_summary ORDER BY price_band;
SELECT * FROM vw_brand_performance ORDER BY product_count DESC LIMIT 10;
SELECT * FROM vw_seller_performance ORDER BY product_count DESC LIMIT 10;
SELECT * FROM vw_rating_distribution WHERE root_category_name = 'Clothing' ORDER BY star_rating DESC;
SELECT * FROM vw_tag_summary ORDER BY product_count DESC;
SELECT * FROM vw_review_topic_summary ORDER BY total_mentions DESC LIMIT 10;






-- =============================================
-- Walmart Products Database stored_procedures
-- =============================================
 
USE walmart_db;
 
 
-- ----------------------------------
-- 1. sp_get_product_details
-- ----------------------------------
DROP PROCEDURE IF EXISTS sp_get_product_details;
 
DELIMITER $$
CREATE PROCEDURE sp_get_product_details(IN p_product_id BIGINT UNSIGNED)
BEGIN
    -- Stop with a clear message if the product does not exist
    IF NOT EXISTS (SELECT 1 FROM products WHERE product_id = p_product_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Product not found';
    END IF;
 
    SELECT * FROM vw_product_details WHERE product_id = p_product_id;
 
    SELECT color_name FROM product_color WHERE product_id = p_product_id ORDER BY color_name;
 
    SELECT size_name FROM product_size WHERE product_id = p_product_id ORDER BY size_name;
END$$
DELIMITER ;



-- ----------------------------------
-- 2. sp_search_products
-- ----------------------------------
DROP PROCEDURE IF EXISTS sp_search_products;
 
DELIMITER $$
CREATE PROCEDURE sp_search_products(
    IN p_root_category VARCHAR(100),
    IN p_brand VARCHAR(150),
    IN p_min_price DECIMAL(10,2),
    IN p_max_price DECIMAL(10,2)
)
BEGIN
    IF p_min_price > p_max_price THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Minimum price cannot be greater than maximum price';
    END IF;
 
    SELECT product_id, product_name, brand_name, root_category_name, category_name,
           final_price, discount_pct, rating, review_count
    FROM vw_product_details
    WHERE (p_root_category IS NULL OR root_category_name = p_root_category)
      AND (p_brand IS NULL OR brand_name = p_brand)
      AND (p_min_price IS NULL OR final_price >= p_min_price)
      AND (p_max_price IS NULL OR final_price <= p_max_price)
    ORDER BY rating DESC, review_count DESC;
END$$
DELIMITER ;
 
 

-- ----------------------------------
-- 3. sp_top_rated_products
-- ----------------------------------
DROP PROCEDURE IF EXISTS sp_top_rated_products;
 
DELIMITER $$
CREATE PROCEDURE sp_top_rated_products(
    IN p_root_category VARCHAR(100),
    IN p_limit INT
)
BEGIN
    IF p_limit IS NULL OR p_limit < 1 OR p_limit > 100 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Limit must be between 1 and 100';
    END IF;
 
    SELECT product_id, product_name, brand_name, root_category_name,
           final_price, rating, review_count
    FROM vw_product_details
    WHERE (p_root_category IS NULL OR root_category_name = p_root_category)
      AND review_count >= 10
    ORDER BY rating DESC, review_count DESC
    LIMIT p_limit;
END$$
DELIMITER ;



-- ----------------------------------
-- 4. sp_brand_summary
-- ----------------------------------
DROP PROCEDURE IF EXISTS sp_brand_summary;
 
DELIMITER $$
CREATE PROCEDURE sp_brand_summary(IN p_brand VARCHAR(150))
BEGIN
    IF NOT EXISTS (SELECT 1 FROM dim_brand WHERE brand_name = p_brand) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Brand not found';
    END IF;
 
    SELECT * FROM vw_brand_performance WHERE brand_name = p_brand;
 
    SELECT product_id, product_name, root_category_name, final_price, discount_pct, rating, review_count
    FROM vw_product_details
    WHERE brand_name = p_brand
    ORDER BY review_count DESC
    LIMIT 5;
END$$
DELIMITER ;


 
-- ----------------------------------
-- 5. sp_products_by_tag
-- ----------------------------------
DROP PROCEDURE IF EXISTS sp_products_by_tag;

DELIMITER $$
CREATE PROCEDURE sp_products_by_tag(IN p_tag VARCHAR(100))
BEGIN
    IF NOT EXISTS (SELECT 1 FROM product_tag WHERE tag_name = p_tag) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tag not found';
    END IF;

    SELECT d.product_id, d.product_name, d.brand_name, d.root_category_name,
           d.final_price, d.discount_pct, d.rating, d.review_count
    FROM product_tag t
    JOIN vw_product_details d ON d.product_id = t.product_id
    WHERE t.tag_name = p_tag
    ORDER BY d.review_count DESC;
END$$
DELIMITER ;
 
 

-- =============================================
-- Verify
-- =============================================
SELECT routine_name
FROM information_schema.routines
WHERE routine_schema = 'walmart_db' AND routine_type = 'PROCEDURE'
ORDER BY routine_name;
 
CALL sp_get_product_details(430528189);
CALL sp_search_products('Home', NULL, 20, 50);
CALL sp_top_rated_products('Clothing', 10);
CALL sp_brand_summary('Mellanni');
CALL sp_products_by_tag('Best seller');