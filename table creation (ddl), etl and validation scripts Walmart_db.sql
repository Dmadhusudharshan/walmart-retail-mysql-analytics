-- =============================================
-- Walmart Products Database (DDL) Scripts
-- =============================================

USE walmart_db;

-- Drop tables
DROP TABLE IF EXISTS product_ingredient;
DROP TABLE IF EXISTS product_review_tag;
DROP TABLE IF EXISTS product_tag;
DROP TABLE IF EXISTS product_rating_breakdown;
DROP TABLE IF EXISTS product_specification;
DROP TABLE IF EXISTS product_image;
DROP TABLE IF EXISTS product_size;
DROP TABLE IF EXISTS product_color;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS dim_category;
DROP TABLE IF EXISTS dim_seller;
DROP TABLE IF EXISTS dim_brand;



-- ---------------
-- 1. dim_brand
-- ---------------
CREATE TABLE dim_brand (
    brand_id        INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    brand_name      VARCHAR(150) NOT NULL UNIQUE,
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);


-- -----------------
-- 2. dim_seller
-- -----------------
CREATE TABLE dim_seller (
    seller_id       INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    seller_name     VARCHAR(150) NOT NULL UNIQUE,
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
);


-- --------------------
-- 3. dim_category
-- --------------------
CREATE TABLE dim_category (
    category_id         INT UNSIGNED PRIMARY KEY,
    category_name       VARCHAR(100) NOT NULL,
    parent_category_id  INT UNSIGNED NULL,
    category_level      TINYINT UNSIGNED NOT NULL CHECK (category_level BETWEEN 1 AND 10),
    created_at          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at          DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    -- Top level category has no parent
    CONSTRAINT chk_category_root CHECK ((category_level = 1) = (parent_category_id IS NULL)),

    -- Foreign Keys
    CONSTRAINT fk_category_parent FOREIGN KEY (parent_category_id)
        REFERENCES dim_category (category_id) ON DELETE RESTRICT ON UPDATE RESTRICT,

    -- Indexes
    INDEX idx_category_name  (category_name),
    INDEX idx_category_level (category_level)
);


-- ------------------
-- 4. products
-- ------------------
CREATE TABLE products (
    product_id              BIGINT UNSIGNED PRIMARY KEY,
    gtin                    VARCHAR(14) NULL,
    product_name            VARCHAR(255) NOT NULL,
    description             TEXT NULL,
    brand_id                INT UNSIGNED NOT NULL,
    seller_id               INT UNSIGNED NOT NULL,
    category_id             INT UNSIGNED NOT NULL,
    final_price             DECIMAL(10,2) NOT NULL CHECK (final_price > 0),
    initial_price           DECIMAL(10,2) NOT NULL,
    discount_amount         DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    rating                  DECIMAL(2,1) NOT NULL CHECK (rating BETWEEN 0 AND 5),
    review_count            INT UNSIGNED NOT NULL DEFAULT 0,
    available_for_delivery  TINYINT(1) NOT NULL CHECK (available_for_delivery IN (0, 1)),
    available_for_pickup    TINYINT(1) NOT NULL CHECK (available_for_pickup IN (0, 1)),
    return_policy           VARCHAR(50) NULL,
    return_days             SMALLINT UNSIGNED NULL CHECK (return_days > 0),
    unit                    VARCHAR(10) NULL,
    unit_price              DECIMAL(10,3) NULL,
    main_image              VARCHAR(500) NOT NULL,
    product_url             VARCHAR(500) NOT NULL,
    snapshot_date           DATE NOT NULL,
    created_at              DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at              DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,

    -- Table level checks (compare two columns)
    CONSTRAINT chk_products_initial_price CHECK (initial_price >= final_price),
    CONSTRAINT chk_products_discount CHECK (discount_amount = initial_price - final_price),
    CONSTRAINT chk_products_unit CHECK ((unit IS NULL) = (unit_price IS NULL)),

    -- Foreign Keys
    CONSTRAINT fk_products_brand FOREIGN KEY (brand_id)
        REFERENCES dim_brand (brand_id) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_products_seller FOREIGN KEY (seller_id)
        REFERENCES dim_seller (seller_id) ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_products_category FOREIGN KEY (category_id)
        REFERENCES dim_category (category_id) ON DELETE RESTRICT ON UPDATE CASCADE,

    -- Indexes
    INDEX idx_products_final_price (final_price),
    INDEX idx_products_rating (rating),
    INDEX idx_products_snapshot_date (snapshot_date),
    INDEX idx_products_category_price (category_id, final_price)
);


-- -----------------------
-- 5. product_color
-- -----------------------
CREATE TABLE product_color (
    product_id      BIGINT UNSIGNED NOT NULL,
    color_name      VARCHAR(100) NOT NULL,
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (product_id, color_name),

    -- Foreign Keys
    CONSTRAINT fk_color_product FOREIGN KEY (product_id)
        REFERENCES products (product_id) ON DELETE CASCADE ON UPDATE CASCADE,

    -- Indexes
    INDEX idx_color_name (color_name)
);


-- ---------------------
-- 6. product_size
-- ---------------------
CREATE TABLE product_size (
    product_id      BIGINT UNSIGNED NOT NULL,
    size_name       VARCHAR(100) NOT NULL,
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (product_id, size_name),

    -- Foreign Keys
    CONSTRAINT fk_size_product FOREIGN KEY (product_id)
        REFERENCES products (product_id) ON DELETE CASCADE ON UPDATE CASCADE,

    -- Indexes
    INDEX idx_size_name (size_name)
);


-- ------------------------
-- 7. product_image
-- ------------------------
CREATE TABLE product_image (
    image_id        INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    product_id      BIGINT UNSIGNED NOT NULL,
    image_url       VARCHAR(500) NOT NULL,
    image_order     SMALLINT UNSIGNED NOT NULL,
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    UNIQUE KEY uq_image_url   (product_id, image_url),
    UNIQUE KEY uq_image_order (product_id, image_order),

    -- Foreign Keys
    CONSTRAINT fk_image_product FOREIGN KEY (product_id)
        REFERENCES products (product_id) ON DELETE CASCADE ON UPDATE CASCADE
);


-- --------------------------------
-- 8. product_specification
-- --------------------------------
CREATE TABLE product_specification (
    product_id      BIGINT UNSIGNED NOT NULL,
    spec_name       VARCHAR(100) NOT NULL,
    spec_value      VARCHAR(500) NOT NULL,
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (product_id, spec_name),

    -- Foreign Keys
    CONSTRAINT fk_spec_product FOREIGN KEY (product_id)
        REFERENCES products (product_id) ON DELETE CASCADE ON UPDATE CASCADE,

    -- Indexes
    INDEX idx_spec_name (spec_name)
);


-- ------------------------------------------------
-- 9. product_rating_breakdown
-- One row per star level (1 to 5) for each product
-- ------------------------------------------------
CREATE TABLE product_rating_breakdown (
    product_id      BIGINT UNSIGNED NOT NULL,
    star_rating     TINYINT UNSIGNED NOT NULL CHECK (star_rating BETWEEN 1 AND 5),
    rating_count    INT UNSIGNED NOT NULL DEFAULT 0,
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (product_id, star_rating),

    -- Foreign Keys
    CONSTRAINT fk_rating_product FOREIGN KEY (product_id)
        REFERENCES products (product_id) ON DELETE CASCADE ON UPDATE CASCADE,

    -- Indexes
    INDEX idx_star_rating (star_rating)
);


-- ------------------------
-- 10. product_tag
-- ------------------------
CREATE TABLE product_tag (
    product_id      BIGINT UNSIGNED NOT NULL,
    tag_name        VARCHAR(100) NOT NULL,
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (product_id, tag_name),

    -- Foreign Keys
    CONSTRAINT fk_tag_product FOREIGN KEY (product_id)
        REFERENCES products (product_id) ON DELETE CASCADE ON UPDATE CASCADE,

    -- Indexes
    INDEX idx_tag_name (tag_name)
);


-- --------------------------------
-- 11. product_review_tag
-- --------------------------------
CREATE TABLE product_review_tag (
    product_id      BIGINT UNSIGNED NOT NULL,
    review_tag      VARCHAR(100) NOT NULL,
    mention_count   INT UNSIGNED NOT NULL DEFAULT 0,
    created_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (product_id, review_tag),

    -- Foreign Keys
    CONSTRAINT fk_review_tag_product FOREIGN KEY (product_id)
        REFERENCES products (product_id) ON DELETE CASCADE ON UPDATE CASCADE,

    -- Indexes
    INDEX idx_review_tag (review_tag)
);


-- --------------------------------
-- 12. product_ingredient
-- --------------------------------
CREATE TABLE product_ingredient (
    product_id       BIGINT UNSIGNED NOT NULL,
    ingredient_type  VARCHAR(50) NOT NULL,
    ingredient_text  TEXT NOT NULL,
    created_at       DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,

    PRIMARY KEY (product_id, ingredient_type),

    -- Foreign Keys
    CONSTRAINT fk_ingredient_product FOREIGN KEY (product_id)
        REFERENCES products (product_id) ON DELETE CASCADE ON UPDATE CASCADE
);

-- verifying the rows 
SELECT 'dim_brand' AS table_name, COUNT(*) AS row_count FROM dim_brand
UNION ALL SELECT 'dim_seller', COUNT(*) FROM dim_seller
UNION ALL SELECT 'dim_category', COUNT(*) FROM dim_category
UNION ALL SELECT 'products', COUNT(*) FROM products
UNION ALL SELECT 'product_color', COUNT(*) FROM product_color
UNION ALL SELECT 'product_size', COUNT(*) FROM product_size
UNION ALL SELECT 'product_image', COUNT(*) FROM product_image
UNION ALL SELECT 'product_specification', COUNT(*) FROM product_specification
UNION ALL SELECT 'product_rating_breakdown', COUNT(*) FROM product_rating_breakdown
UNION ALL SELECT 'product_tag', COUNT(*) FROM product_tag
UNION ALL SELECT 'product_review_tag', COUNT(*) FROM product_review_tag
UNION ALL SELECT 'product_ingredient', COUNT(*) FROM product_ingredient;





               /* ------ etl begins ------ */




-- =============================================
-- Walmart Products Database etl_load
-- =============================================
 
USE walmart_db;

SET SQL_SAFE_UPDATES = 0;

INSERT INTO etl_run_log (step_name, status, started_at, run_by)
VALUES ('06_etl_load', 'RUNNING', NOW(), CURRENT_USER());
SET @run_id := LAST_INSERT_ID();

-- Table for category problems (step 4)
CREATE TABLE IF NOT EXISTS etl_category_exception (
    product_id            BIGINT UNSIGNED NOT NULL,
    category_ids          VARCHAR(255) NOT NULL,
    categories            JSON NOT NULL,
    assigned_category_id  INT UNSIGNED NULL,
    note                  VARCHAR(255) NOT NULL,
    run_id                INT NOT NULL,
    logged_at             DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);


START TRANSACTION;

 
-- -----------------------------
-- 1. dim_brand
-- -----------------------------
INSERT INTO dim_brand (brand_name)
SELECT DISTINCT c.brand
FROM stg_walmart_clean c
WHERE NOT EXISTS (SELECT 1 FROM dim_brand b WHERE b.brand_name = c.brand);
 


-- -----------------------------
-- 2. dim_seller
-- -----------------------------
INSERT INTO dim_seller (seller_name)
SELECT DISTINCT c.seller
FROM stg_walmart_clean c
WHERE NOT EXISTS (SELECT 1 FROM dim_seller s WHERE s.seller_name = c.seller);
 

 
-- -----------------------------
-- 3. dim_category
-- -----------------------------
 
-- Checks one ID must always have one name and one parent 
SELECT category_id,
       COUNT(DISTINCT category_name) AS names,
       COUNT(DISTINCT parent_category_id) AS parents
FROM (
    SELECT CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(c.category_ids, ':', jt.lvl + 1), ':', -1) AS UNSIGNED) AS category_id,
           fn_clean_text(jt.cat_name) AS category_name,
           CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(c.category_ids, ':', jt.lvl), ':', -1) AS UNSIGNED) AS parent_category_id
    FROM stg_walmart_clean c
    JOIN JSON_TABLE(c.categories, '$[*]' COLUMNS (lvl FOR ORDINALITY, cat_name VARCHAR(255) PATH '$')) jt
    WHERE CHAR_LENGTH(c.category_ids) - CHAR_LENGTH(REPLACE(c.category_ids, ':', '')) = JSON_LENGTH(c.categories)
) t
GROUP BY category_id
HAVING names > 1 OR parents > 1;
 
-- Insert categories, top level first
INSERT INTO dim_category (category_id, category_name, parent_category_id, category_level)
SELECT category_id, category_name, parent_category_id, category_level
FROM (
    SELECT category_id,
           MIN(category_name) AS category_name,
           MIN(parent_category_id) AS parent_category_id,
           MIN(category_level) AS category_level
    FROM (
        SELECT CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(c.category_ids, ':', jt.lvl + 1), ':', -1) AS UNSIGNED) AS category_id,
               fn_clean_text(jt.cat_name) AS category_name,
               CASE WHEN jt.lvl = 1 THEN NULL
                    ELSE CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(c.category_ids, ':', jt.lvl), ':', -1) AS UNSIGNED)
               END AS parent_category_id,
               jt.lvl AS category_level
        FROM stg_walmart_clean c
        JOIN JSON_TABLE(c.categories, '$[*]' COLUMNS (lvl FOR ORDINALITY, cat_name VARCHAR(255) PATH '$')) jt
        WHERE CHAR_LENGTH(c.category_ids) - CHAR_LENGTH(REPLACE(c.category_ids, ':', '')) = JSON_LENGTH(c.categories)
    ) t
    GROUP BY category_id
) cat
WHERE NOT EXISTS (SELECT 1 FROM dim_category d WHERE d.category_id = cat.category_id)
ORDER BY category_level, category_id;



-- -----------------------------
-- 4. Category for each product
-- -----------------------------

DELETE FROM etl_category_exception;
 
DROP TEMPORARY TABLE IF EXISTS tmp_product_category;
CREATE TEMPORARY TABLE tmp_product_category (
    product_id   BIGINT UNSIGNED NOT NULL PRIMARY KEY,
    category_id  INT UNSIGNED    NULL
);
 
-- Normal rows
INSERT INTO tmp_product_category (product_id, category_id)
SELECT c.product_id, CAST(SUBSTRING_INDEX(c.category_ids, ':', -1) AS UNSIGNED)
FROM stg_walmart_clean c
WHERE CHAR_LENGTH(c.category_ids) - CHAR_LENGTH(REPLACE(c.category_ids, ':', '')) = JSON_LENGTH(c.categories);
 
-- Mismatch rows: confirms deepest level
INSERT INTO tmp_product_category (product_id, category_id)
SELECT c.product_id,
       (SELECT d.category_id
        FROM JSON_TABLE(c.categories, '$[*]' COLUMNS (lvl FOR ORDINALITY, cat_name VARCHAR(255) PATH '$')) jt
        JOIN dim_category d
          ON d.category_id    = CAST(SUBSTRING_INDEX(SUBSTRING_INDEX(c.category_ids, ':', jt.lvl + 1), ':', -1) AS UNSIGNED)
         AND d.category_name  = fn_clean_text(jt.cat_name)
         AND d.category_level = jt.lvl
        ORDER BY jt.lvl DESC
        LIMIT 1)
FROM stg_walmart_clean c
WHERE CHAR_LENGTH(c.category_ids) - CHAR_LENGTH(REPLACE(c.category_ids, ':', '')) <> JSON_LENGTH(c.categories);
 
INSERT INTO etl_category_exception (product_id, category_ids, categories, assigned_category_id, note, run_id)
SELECT c.product_id, c.category_ids, c.categories, t.category_id,
       CASE WHEN t.category_id IS NULL
            THEN 'No level could be confirmed - product not loaded'
            ELSE 'ID count does not match name count - linked to deepest confirmed level'
       END,
       @run_id
FROM stg_walmart_clean c
JOIN tmp_product_category t ON t.product_id = c.product_id
WHERE CHAR_LENGTH(c.category_ids) - CHAR_LENGTH(REPLACE(c.category_ids, ':', '')) <> JSON_LENGTH(c.categories);



-- -----------------------------
-- 5. products
-- -----------------------------
INSERT INTO products (
    product_id, gtin, product_name, description,
    brand_id, seller_id, category_id,
    final_price, initial_price, discount_amount,
    rating, review_count,
    available_for_delivery, available_for_pickup,
    return_policy, return_days, unit, unit_price,
    main_image, product_url, snapshot_date
)
SELECT * FROM (
    SELECT c.product_id, c.gtin, c.product_name, c.description,
           b.brand_id, s.seller_id, t.category_id,
           c.final_price, c.initial_price, c.discount_amount,
           c.rating, c.review_count,
           c.available_for_delivery, c.available_for_pickup,
           c.return_policy, c.return_days, c.unit, c.unit_price,
           c.main_image, c.product_url, c.snapshot_date
    FROM stg_walmart_clean c
    JOIN dim_brand  b ON b.brand_name  = c.brand
    JOIN dim_seller s ON s.seller_name = c.seller
    JOIN tmp_product_category t ON t.product_id = c.product_id
    WHERE t.category_id IS NOT NULL
) AS src
ON DUPLICATE KEY UPDATE
    gtin = src.gtin,
    product_name = src.product_name,
    description = src.description,
    brand_id = src.brand_id,
    seller_id = src.seller_id,
    category_id = src.category_id,
    final_price = src.final_price,
    initial_price = src.initial_price,
    discount_amount = src.discount_amount,
    rating = src.rating,
    review_count = src.review_count,
    available_for_delivery = src.available_for_delivery,
    available_for_pickup = src.available_for_pickup,
    return_policy = src.return_policy,
    return_days = src.return_days,
    unit = src.unit,
    unit_price = src.unit_price,
    main_image = src.main_image,
    product_url = src.product_url,
    snapshot_date = src.snapshot_date;



-- -----------------------------
-- 6. Child tables
-- -----------------------------


-- 6a. Remove old child rows for the products being loaded
DELETE pc FROM product_color pc JOIN products p ON p.product_id = pc.product_id JOIN stg_walmart_clean c ON c.product_id = p.product_id;
DELETE ps FROM product_size ps JOIN products p ON p.product_id = ps.product_id JOIN stg_walmart_clean c ON c.product_id = p.product_id;
DELETE pi FROM product_image pi JOIN products p ON p.product_id = pi.product_id JOIN stg_walmart_clean c ON c.product_id = p.product_id;
DELETE sp FROM product_specification sp JOIN products p ON p.product_id = sp.product_id JOIN stg_walmart_clean c ON c.product_id = p.product_id;
DELETE rb FROM product_rating_breakdown rb JOIN products p ON p.product_id = rb.product_id JOIN stg_walmart_clean c ON c.product_id = p.product_id;
DELETE pt FROM product_tag pt JOIN products p ON p.product_id = pt.product_id JOIN stg_walmart_clean c ON c.product_id = p.product_id;
DELETE rt FROM product_review_tag rt JOIN products p ON p.product_id = rt.product_id JOIN stg_walmart_clean c ON c.product_id = p.product_id;
DELETE ig FROM product_ingredient ig JOIN products p ON p.product_id = ig.product_id JOIN stg_walmart_clean c ON c.product_id = p.product_id;
 
 
-- 6b. product_color
INSERT INTO product_color (product_id, color_name)
SELECT product_id, color_name
FROM (
    SELECT c.product_id,
           fn_clean_text(jt.val) AS color_name,
           ROW_NUMBER() OVER (PARTITION BY c.product_id, fn_clean_text(jt.val) COLLATE utf8mb4_unicode_ci
                              ORDER BY jt.pos) AS rn
    FROM stg_walmart_clean c
    JOIN products p ON p.product_id = c.product_id
    JOIN JSON_TABLE(c.colors, '$[*]' COLUMNS (pos FOR ORDINALITY, val VARCHAR(255) PATH '$')) jt
) x
WHERE rn = 1 AND color_name IS NOT NULL;
 
 
-- 6c. product_size
INSERT INTO product_size (product_id, size_name)
SELECT product_id, size_name
FROM (
    SELECT c.product_id,
           fn_clean_text(jt.val) AS size_name,
           ROW_NUMBER() OVER (PARTITION BY c.product_id, fn_clean_text(jt.val) COLLATE utf8mb4_unicode_ci
                              ORDER BY jt.pos) AS rn
    FROM stg_walmart_clean c
    JOIN products p ON p.product_id = c.product_id
    JOIN JSON_TABLE(c.sizes, '$[*]' COLUMNS (pos FOR ORDINALITY, val VARCHAR(255) PATH '$')) jt
) x
WHERE rn = 1 AND size_name IS NOT NULL;
 
 
-- 6d. product_image
INSERT INTO product_image (product_id, image_url, image_order)
SELECT product_id, image_url, image_order
FROM (
    SELECT c.product_id,
           TRIM(jt.val) AS image_url,
           jt.pos       AS image_order,
           ROW_NUMBER() OVER (PARTITION BY c.product_id, TRIM(jt.val) ORDER BY jt.pos) AS rn
    FROM stg_walmart_clean c
    JOIN products p ON p.product_id = c.product_id
    JOIN JSON_TABLE(c.image_urls, '$[*]' COLUMNS (pos FOR ORDINALITY, val VARCHAR(500) PATH '$')) jt
) x
WHERE rn = 1 AND image_url <> '';
 
 
-- 6e. product_specification
INSERT INTO product_specification (product_id, spec_name, spec_value)
SELECT product_id, spec_name, spec_value
FROM (
    SELECT c.product_id,
           fn_clean_text(jt.spec_name)  AS spec_name,
           fn_clean_text(jt.spec_value) AS spec_value,
           ROW_NUMBER() OVER (PARTITION BY c.product_id, fn_clean_text(jt.spec_name) COLLATE utf8mb4_unicode_ci
                              ORDER BY jt.pos) AS rn
    FROM stg_walmart_clean c
    JOIN products p ON p.product_id = c.product_id
    JOIN JSON_TABLE(c.specifications, '$[*]' COLUMNS (
            pos        FOR ORDINALITY,
            spec_name  VARCHAR(255)  PATH '$.name',
            spec_value VARCHAR(2000) PATH '$.value')) jt
) x
WHERE rn = 1 AND spec_name IS NOT NULL AND spec_value IS NOT NULL;
 
 
-- 6f. product_rating_breakdown 
INSERT INTO product_rating_breakdown (product_id, star_rating, rating_count)
SELECT c.product_id, 5, c.five_star_count  FROM stg_walmart_clean c JOIN products p ON p.product_id = c.product_id
UNION ALL
SELECT c.product_id, 4, c.four_star_count  FROM stg_walmart_clean c JOIN products p ON p.product_id = c.product_id
UNION ALL
SELECT c.product_id, 3, c.three_star_count FROM stg_walmart_clean c JOIN products p ON p.product_id = c.product_id
UNION ALL
SELECT c.product_id, 2, c.two_star_count   FROM stg_walmart_clean c JOIN products p ON p.product_id = c.product_id
UNION ALL
SELECT c.product_id, 1, c.one_star_count   FROM stg_walmart_clean c JOIN products p ON p.product_id = c.product_id;
 
 
-- 6g. product_tag 
INSERT INTO product_tag (product_id, tag_name)
SELECT product_id, tag_name
FROM (
    SELECT c.product_id,
           fn_clean_text(jt.val) AS tag_name,
           ROW_NUMBER() OVER (PARTITION BY c.product_id, fn_clean_text(jt.val) COLLATE utf8mb4_unicode_ci
                              ORDER BY jt.pos) AS rn
    FROM stg_walmart_clean c
    JOIN products p ON p.product_id = c.product_id
    JOIN JSON_TABLE(c.tags, '$[*]' COLUMNS (pos FOR ORDINALITY, val VARCHAR(255) PATH '$')) jt
    WHERE c.tags IS NOT NULL
) x
WHERE rn = 1 AND tag_name IS NOT NULL;
 
 
-- 6h. product_review_tag
INSERT INTO product_review_tag (product_id, review_tag, mention_count)
SELECT product_id, review_tag, mention_count
FROM (
    SELECT c.product_id,
           fn_clean_text(REGEXP_REPLACE(jt.val, ' \\([0-9]+\\)$', ''))                  AS review_tag,
           CAST(REPLACE(REGEXP_SUBSTR(jt.val, '[0-9]+\\)$'), ')', '') AS UNSIGNED)      AS mention_count,
           ROW_NUMBER() OVER (PARTITION BY c.product_id,
                              fn_clean_text(REGEXP_REPLACE(jt.val, ' \\([0-9]+\\)$', '')) COLLATE utf8mb4_unicode_ci
                              ORDER BY jt.pos) AS rn
    FROM stg_walmart_clean c
    JOIN products p ON p.product_id = c.product_id
    JOIN JSON_TABLE(c.review_tags, '$[*]' COLUMNS (pos FOR ORDINALITY, val VARCHAR(255) PATH '$')) jt
) x
WHERE rn = 1 AND review_tag IS NOT NULL;
 
 
-- 6i. product_ingredient
INSERT INTO product_ingredient (product_id, ingredient_type, ingredient_text)
SELECT product_id, ingredient_type, ingredient_text
FROM (
    SELECT c.product_id,
           fn_clean_text(jt.ing_type) AS ingredient_type,
           fn_clean_text(jt.ing_text) AS ingredient_text,
           ROW_NUMBER() OVER (PARTITION BY c.product_id, fn_clean_text(jt.ing_type) COLLATE utf8mb4_unicode_ci
                              ORDER BY jt.pos) AS rn
    FROM stg_walmart_clean c
    JOIN products p ON p.product_id = c.product_id
    JOIN JSON_TABLE(c.ingredients_full, '$[*]' COLUMNS (
            pos      FOR ORDINALITY,
            ing_type VARCHAR(100) PATH '$.type',
            ing_text VARCHAR(4000) PATH '$.values')) jt
    WHERE c.ingredients_full IS NOT NULL
) x
WHERE rn = 1 AND ingredient_type IS NOT NULL AND ingredient_text IS NOT NULL;



-- -----------------------------
-- 7. Close the run log
-- -----------------------------
SET @rows_in  := (SELECT COUNT(*) FROM stg_walmart_clean);
SET @rows_out := (SELECT COUNT(*) FROM stg_walmart_clean c JOIN products p ON p.product_id = c.product_id);

COMMIT;

UPDATE etl_run_log
SET rows_in = @rows_in,
    rows_out = @rows_out,
    rows_rejected = @rows_in - @rows_out,
    status = IF(@rows_in = @rows_out, 'SUCCESS', 'CHECK_MISSING_PRODUCTS'),
    finished_at = NOW(),
    notes = CONCAT('category exceptions: ', (SELECT COUNT(*) FROM etl_category_exception))
WHERE run_id = @run_id;
 
SET SQL_SAFE_UPDATES = 1;
 


-- -----------------------------
-- 8. Verify
-- -----------------------------
 
-- Run log
SELECT run_id, step_name, status, rows_in, rows_out, rows_rejected, notes
FROM etl_run_log
WHERE run_id = @run_id;
 
-- Row count per table
SELECT 'dim_brand' AS table_name, COUNT(*) AS row_count FROM dim_brand
UNION ALL SELECT 'dim_seller', COUNT(*) FROM dim_seller
UNION ALL SELECT 'dim_category', COUNT(*) FROM dim_category
UNION ALL SELECT 'products', COUNT(*) FROM products
UNION ALL SELECT 'product_color', COUNT(*) FROM product_color
UNION ALL SELECT 'product_size', COUNT(*) FROM product_size
UNION ALL SELECT 'product_image', COUNT(*) FROM product_image
UNION ALL SELECT 'product_specification', COUNT(*) FROM product_specification
UNION ALL SELECT 'product_rating_breakdown', COUNT(*) FROM product_rating_breakdown
UNION ALL SELECT 'product_tag', COUNT(*) FROM product_tag
UNION ALL SELECT 'product_review_tag', COUNT(*) FROM product_review_tag
UNION ALL SELECT 'product_ingredient', COUNT(*) FROM product_ingredient;
 
-- Category exception
SELECT product_id, category_ids, categories, assigned_category_id, note
FROM etl_category_exception;
 
-- Quick look: one product with its brand, seller and category
SELECT p.product_id, p.product_name, b.brand_name, s.seller_name, d.category_name, p.final_price, p.rating
FROM products p
JOIN dim_brand b ON b.brand_id = p.brand_id
JOIN dim_seller s ON s.seller_id = p.seller_id
JOIN dim_category d ON d.category_id = p.category_id
LIMIT 10;






-- =============================================
-- Walmart Products Database data_validation
-- =============================================
 
USE walmart_db;
 
 
-- -----------------------------------
-- Validation rules
-- -----------------------------------
SELECT check_no, check_name, failed_rows,
       IF(failed_rows = 0, 'PASS', 'FAIL') AS result
FROM (
 
    -- 1. Row count: every clean product is loaded
    SELECT 1 AS check_no, 'Clean product missing from products' AS check_name,
           COUNT(*) AS failed_rows
    FROM stg_walmart_clean c
    WHERE c.product_id NOT IN (SELECT product_id FROM products)
 
    -- 2-4. Every product has a valid brand, seller and category
    UNION ALL
    SELECT 2, 'Product without a valid brand', COUNT(*)
    FROM products p LEFT JOIN dim_brand b ON b.brand_id = p.brand_id
    WHERE b.brand_id IS NULL
 
    UNION ALL
    SELECT 3, 'Product without a valid seller', COUNT(*)
    FROM products p LEFT JOIN dim_seller s ON s.seller_id = p.seller_id
    WHERE s.seller_id IS NULL
 
    UNION ALL
    SELECT 4, 'Product without a valid category', COUNT(*)
    FROM products p LEFT JOIN dim_category d ON d.category_id = p.category_id
    WHERE d.category_id IS NULL
 
    -- 5. Category tree: every parent exists
    UNION ALL
    SELECT 5, 'Category whose parent does not exist', COUNT(*)
    FROM dim_category d
    WHERE d.parent_category_id IS NOT NULL
      AND d.parent_category_id NOT IN (SELECT category_id FROM dim_category)
 
    -- 6-9. Price and rating rules
    UNION ALL
    SELECT 6, 'Final price zero or negative', COUNT(*)
    FROM products WHERE final_price <= 0
 
    UNION ALL
    SELECT 7, 'Initial price lower than final price', COUNT(*)
    FROM products WHERE initial_price < final_price
 
    UNION ALL
    SELECT 8, 'Discount not equal to initial price - final price', COUNT(*)
    FROM products WHERE discount_amount <> initial_price - final_price
 
    UNION ALL
    SELECT 9, 'Rating outside 0 to 5', COUNT(*)
    FROM products WHERE rating NOT BETWEEN 0 AND 5
 
    -- 10-11. Rating breakdown matches review count
    UNION ALL
    SELECT 10, 'Product without 5 star rows', COUNT(*)
    FROM (SELECT p.product_id
          FROM products p
          LEFT JOIN product_rating_breakdown r ON r.product_id = p.product_id
          GROUP BY p.product_id
          HAVING COUNT(r.star_rating) <> 5) x
 
    UNION ALL
    SELECT 11, 'Star counts do not add up to review count', COUNT(*)
    FROM (SELECT p.product_id
          FROM products p
          JOIN product_rating_breakdown r ON r.product_id = p.product_id
          GROUP BY p.product_id, p.review_count
          HAVING SUM(r.rating_count) <> p.review_count) x
 
    -- 12. Every product has at least one image
    UNION ALL
    SELECT 12, 'Product without any image', COUNT(*)
    FROM products
    WHERE product_id NOT IN (SELECT product_id FROM product_image)
 
    -- 13. Colors in the source were loaded
    UNION ALL
    SELECT 13, 'Source has colors but none loaded', COUNT(*)
    FROM stg_walmart_clean c
    WHERE JSON_LENGTH(c.colors) > 0
      AND c.product_id NOT IN (SELECT product_id FROM product_color)
 
    -- 14. No brand stored twice in different case (Nike / NIKE)
    UNION ALL
    SELECT 14, 'Brand repeated in different letter case', COUNT(*)
    FROM (SELECT LOWER(brand_name) FROM dim_brand
          GROUP BY LOWER(brand_name) HAVING COUNT(*) > 1) x
 
    -- 15. No extra spaces in names
    UNION ALL
    SELECT 15, 'Product name with extra spaces', COUNT(*)
    FROM products
    WHERE CHAR_LENGTH(product_name) <> CHAR_LENGTH(TRIM(product_name))
       OR product_name LIKE '%  %'
 
    -- 16. URLs are valid links (not wrapped in quotes)
    UNION ALL
    SELECT 16, 'Image or product URL not starting with https://', COUNT(*)
    FROM products
    WHERE main_image NOT LIKE 'https://%' OR product_url NOT LIKE 'https://%'
 
) checks
ORDER BY check_no;
 
 
-- -----------------------------------------------------------
-- Expected Source Data Exceptions (Known from Data Profiling)
-- -----------------------------------------------------------
SELECT 'Products without GTIN (source had none)' AS info, COUNT(*) AS row_count FROM products WHERE gtin IS NULL
UNION ALL
SELECT 'Products linked to a parent category (category ID issue)', COUNT(*) FROM etl_category_exception
UNION ALL
SELECT 'Products without free returns', COUNT(*) FROM products WHERE return_days IS NULL;