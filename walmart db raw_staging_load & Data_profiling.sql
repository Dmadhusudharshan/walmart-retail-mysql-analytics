DROP DATABASE IF EXISTS walmart_db;


CREATE DATABASE walmart_db
CHARACTER SET utf8mb4
COLLATE utf8mb4_unicode_ci;


USE walmart_db;

 
DROP TABLE IF EXISTS stg_walmart_raw;


-- -------------------------------------------------------
-- -- Staging Layer: Raw Data Ingestion & Audit Validation
-- -------------------------------------------------------
CREATE TABLE stg_walmart_raw (
    stg_row_id INT AUTO_INCREMENT PRIMARY KEY,
    timestamp TEXT,
    url TEXT,
    final_price TEXT,
    sku TEXT,
    currency TEXT,
    gtin TEXT,
    specifications LONGTEXT,
    image_urls LONGTEXT,
    top_reviews LONGTEXT,
    rating_stars TEXT,
    related_pages LONGTEXT,
    available_for_delivery TEXT,
    available_for_pickup TEXT,
    brand TEXT,
    breadcrumbs LONGTEXT,
    category_ids TEXT,
    review_count TEXT,
    description LONGTEXT,
    product_id TEXT,
    product_name TEXT,
    review_tags LONGTEXT,
    category_url TEXT,
    category_name TEXT,
    category_path TEXT,
    root_category_url TEXT,
    root_category_name TEXT,
    upc TEXT,
    tags LONGTEXT,
    main_image TEXT,
    rating TEXT,
    unit_price TEXT,
    unit TEXT,
    aisle TEXT,
    free_returns TEXT,
    sizes LONGTEXT,
    colors LONGTEXT,
    seller TEXT,
    other_attributes LONGTEXT,
    customer_reviews LONGTEXT,
    ingredients LONGTEXT,
    initial_price TEXT,
    discount TEXT,
    ingredients_full LONGTEXT,
    categories LONGTEXT,
    -- audit columns: when and from which file this row arrived
    source_file VARCHAR(255) DEFAULT 'walmart-products 2.csv',
    loaded_at DATETIME DEFAULT CURRENT_TIMESTAMP
);




-- ===========================
-- load the csv into stg table
-- ===========================

SET GLOBAL local_infile = 1;


LOAD DATA LOCAL INFILE 'C:/Users/Madhu/Downloads/walmart-products 2.csv'
INTO TABLE stg_walmart_raw
CHARACTER SET utf8mb4
FIELDS TERMINATED BY ','
       OPTIONALLY ENCLOSED BY '"'
       ESCAPED BY ''
LINES  TERMINATED BY '\n'
IGNORE 1 LINES
(`timestamp`, url, final_price, sku, currency, gtin, specifications, image_urls,
 top_reviews, rating_stars, related_pages, available_for_delivery, available_for_pickup,
 brand, breadcrumbs, category_ids, review_count, description, product_id, product_name,
 review_tags, category_url, category_name, category_path, root_category_url,
 root_category_name, upc, tags, main_image, rating, unit_price, unit, aisle,
 free_returns, sizes, colors, seller, other_attributes, customer_reviews, ingredients,
 initial_price, discount, ingredients_full, categories);
 

-- stg_walmart_row_count
SELECT COUNT(*) FROM stg_walmart_raw;

SELECT stg_row_id, product_id, brand, final_price, rating, root_category_name
FROM stg_walmart_raw
LIMIT 5;

SELECT COUNT(*) AS broken_categories_rows
FROM stg_walmart_raw
WHERE categories NOT LIKE '[%]';

SELECT COUNT(*) AS invalid_json_rows
FROM stg_walmart_raw
WHERE JSON_VALID(specifications) = 0
   OR JSON_VALID(colors)         = 0
   OR JSON_VALID(categories)     = 0;
   
   
   


/* ================================================
   Data profiling - finding data quality issues
   ================================================ */

USE walmart_db;


DROP TABLE IF EXISTS dq_profile_log;
 
CREATE TABLE dq_profile_log (
    check_id        INT AUTO_INCREMENT PRIMARY KEY,
    check_stage     VARCHAR(20) NOT NULL DEFAULT 'BEFORE_CLEAN',
    check_category  VARCHAR(40) NOT NULL,
    column_name     VARCHAR(64) NOT NULL,
    check_name      VARCHAR(200) NOT NULL,
    issue_count     INT NOT NULL,
    total_rows      INT NOT NULL,
    issue_pct       DECIMAL(5,2) GENERATED ALWAYS AS (ROUND(issue_count * 100 / total_rows, 2)) STORED,
    action_planned  VARCHAR(255),
    checked_at      DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);
 

SET @total := (SELECT COUNT(*) FROM stg_walmart_raw);
SELECT @total AS total_rows_in_staging;
 
 
/* ---------------------------------------------------------------------
   1. FINDING MISSING VALUES
   --------------------------------------------------------------------- */
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'MISSING', 'gtin', 'blank / null / empty', SUM(gtin IS NULL OR TRIM(gtin) IN ('','null','[]','{}')), @total, 'Store as NULL; column allows NULL' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'upc', 'blank / null / empty', SUM(upc IS NULL OR TRIM(upc) IN ('','null','[]','{}')), @total, 'Store as NULL; column allows NULL' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'description', 'blank / null / empty', SUM(description IS NULL OR TRIM(description) IN ('','null','[]','{}')), @total, 'Store as NULL' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'initial_price', 'blank / null / empty', SUM(initial_price IS NULL OR TRIM(initial_price) IN ('','null','[]','{}')), @total, 'Not on sale -> set initial_price = final_price' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'discount', 'blank / null / empty', SUM(discount IS NULL OR TRIM(discount) IN ('','null','[]','{}')), @total, 'Not on sale -> set discount = 0.00' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'free_returns', 'blank / null / empty', SUM(free_returns IS NULL OR TRIM(free_returns) IN ('','null','[]','{}')), @total, 'Store return_days as NULL (policy unknown)' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'unit', 'blank / null / empty', SUM(unit IS NULL OR TRIM(unit) IN ('','null','[]','{}')), @total, 'Expected: only grocery/beauty have unit pricing. Keep NULL' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'unit_price', 'blank / null / empty', SUM(unit_price IS NULL OR TRIM(unit_price) IN ('','null','[]','{}')), @total, 'Expected: same rows as unit. Keep NULL' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'aisle', 'blank / null / empty', SUM(aisle IS NULL OR TRIM(aisle) IN ('','null','[]','{}')), @total, 'DROP column (95% empty, no reporting value)' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'tags', 'blank / null / empty', SUM(tags IS NULL OR TRIM(tags) IN ('','null','[]','{}')), @total, 'No child rows created for these products' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'related_pages', 'blank / null / empty', SUM(related_pages IS NULL OR TRIM(related_pages) IN ('','null','[]','{}')), @total, 'DROP column (web links, no reporting value)' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'other_attributes', 'blank / null / empty', SUM(other_attributes IS NULL OR TRIM(other_attributes) IN ('','null','[]','{}')), @total, 'DROP column (duplicate of specifications)' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'ingredients_full', 'blank / null / empty', SUM(ingredients_full IS NULL OR TRIM(ingredients_full) IN ('','null','[]','{}')), @total, 'Expected: only food/beauty. Load non-empty rows only' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'sizes', 'blank / null / empty', SUM(sizes IS NULL OR TRIM(sizes) IN ('','null','[]','{}')), @total, 'No child rows created for these products' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'colors', 'blank / null / empty', SUM(colors IS NULL OR TRIM(colors) IN ('','null','[]','{}')), @total, 'No child rows created for these products' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'review_tags', 'blank / null / empty', SUM(review_tags IS NULL OR TRIM(review_tags) IN ('','null','[]','{}')), @total, 'No child rows created for these products' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'product_id', 'blank / null / empty (must be 0)', SUM(product_id IS NULL OR TRIM(product_id) IN ('','null')), @total, 'Primary key: any missing row would be rejected' FROM stg_walmart_raw
UNION ALL SELECT 'MISSING', 'final_price', 'blank / null / empty (must be 0)', SUM(final_price IS NULL OR TRIM(final_price) IN ('','null')), @total, 'Mandatory field: NOT NULL in final table' FROM stg_walmart_raw;

 
/* ---------------------------------------------------------------------
   2. FINDING DUPLICATES
   --------------------------------------------------------------------- */
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'DUPLICATE', 'product_id', 'same product_id on more than one row',
          COALESCE(SUM(cnt), 0), @total, 'Keep first row only (ROW_NUMBER) if any found'
          FROM (SELECT product_id, COUNT(*) AS cnt FROM stg_walmart_raw GROUP BY product_id HAVING COUNT(*) > 1) d
UNION ALL SELECT 'DUPLICATE', 'sku', 'same sku on more than one row',
          COALESCE(SUM(cnt), 0), @total, 'Unique constraint in final table'
          FROM (SELECT sku, COUNT(*) AS cnt FROM stg_walmart_raw GROUP BY sku HAVING COUNT(*) > 1) d
UNION ALL SELECT 'DUPLICATE', 'url', 'same url on more than one row',
          COALESCE(SUM(cnt), 0), @total, 'None expected'
          FROM (SELECT url, COUNT(*) AS cnt FROM stg_walmart_raw GROUP BY url HAVING COUNT(*) > 1) d
UNION ALL SELECT 'DUPLICATE', 'product_name + brand', 'same name and brand, different product_id',
          COALESCE(SUM(cnt), 0), @total, 'KEEP: separate listings/variants with own IDs and prices. Flag only'
          FROM (SELECT product_name, brand, COUNT(*) AS cnt FROM stg_walmart_raw GROUP BY product_name, brand HAVING COUNT(*) > 1) d;
 
 
/* ------------------------------------------------------------
   3. INCORRECT DATA TYPES
   ------------------------------------------------------------ */
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'DATA_TYPE', 'final_price', 'stored in scientific notation (e.g. 2.29e+01)',
		  SUM(final_price LIKE '%e+%' OR final_price LIKE '%E+%'), @total, 'CAST(final_price AS DECIMAL(10,2)) converts 2.29e+01 -> 22.90' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'final_price', 'not a valid number at all',
		  SUM(final_price NOT REGEXP '^[0-9]+(\\.[0-9]+)?([eE][+-]?[0-9]+)?$'), @total, 'Must be 0' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'discount', 'number stored with $ sign (e.g. $22.92)',
          SUM(discount LIKE '$%'), @total, 'REPLACE(discount,''$'','''') then CAST to DECIMAL(10,2)' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'initial_price', 'filled but not a valid number',
		  SUM(TRIM(initial_price) <> '' AND initial_price NOT REGEXP '^[0-9]+(\\.[0-9]+)?$'), @total, 'CAST to DECIMAL(10,2)' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'rating', 'not a valid decimal',
          SUM(rating NOT REGEXP '^[0-9]+(\\.[0-9]+)?$'), @total, 'CAST to DECIMAL(2,1)' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'review_count', 'not a whole number',
          SUM(review_count NOT REGEXP '^[0-9]+$'), @total, 'CAST to INT UNSIGNED' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'product_id', 'not a whole number',
          SUM(product_id NOT REGEXP '^[0-9]+$'), @total, 'CAST to BIGINT (IDs exceed INT range)' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'timestamp', 'datetime text with milliseconds (.000)',
          SUM(`timestamp` LIKE '%.000'), @total, 'Convert to DATE: time part is always 00:00:00' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'available_for_delivery', 'true/false stored as text',
          SUM(LOWER(available_for_delivery) IN ('true','false')), @total, 'Convert to TINYINT(1): true=1, false=0' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'available_for_pickup',   'true/false stored as text',
          SUM(LOWER(available_for_pickup) IN ('true','false')), @total, 'Convert to TINYINT(1): true=1, false=0' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'free_returns',  'number of days hidden inside a sentence',
          SUM(free_returns LIKE 'Free %-day returns'), @total, 'Extract digits -> return_days INT' FROM stg_walmart_raw;
          
          
/* ---------------------------------------------------------------------
   4. INCONSISTENT FORMATS
   --------------------------------------------------------------------- */
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'FORMAT', 'unit', 'synonym: ounces (same as oz)',
          SUM(unit = 'ounces'), @total, 'Standardise ounces -> oz. count/ea/ca kept as-is: meaning not provable from data' FROM stg_walmart_raw
UNION ALL SELECT 'FORMAT', 'free_returns', 'text without a day count (e.g. "Return policy")',
          SUM(TRIM(free_returns) <> '' AND free_returns NOT LIKE 'Free %-day returns'), @total, 'return_days = NULL, keep original text in return_policy' FROM stg_walmart_raw
UNION ALL SELECT 'FORMAT', 'timestamp', 'number of different scrape dates',
          COUNT(DISTINCT LEFT(`timestamp`, 10)), @total, 'Info only: data captured on 2 days. Stored as snapshot_date' FROM stg_walmart_raw
UNION ALL SELECT 'FORMAT', 'category_path', 'holds a URL (/cp/...) not a readable path',
          SUM(category_path LIKE '/cp/%' OR category_path LIKE '/browse/%'), @total, 'DROP: real hierarchy comes from categories JSON' FROM stg_walmart_raw;

SELECT unit, COUNT(*) AS products 
FROM stg_walmart_raw 
GROUP BY unit 
ORDER BY products DESC;


/* ---------------------------------------------------------------------
   5. REDUNDANT COLUMNS (fails 3NF: same fact stored twice)
   --------------------------------------------------------------------- */
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'REDUNDANT', 'sku', 'sku equals product_id', SUM(sku = product_id), @total, 'If 100%: keep sku as a column but product_id is the key' FROM stg_walmart_raw
UNION ALL SELECT 'REDUNDANT', 'upc', 'upc equals gtin', SUM(upc = gtin), @total, 'If 100%: keep gtin only' FROM stg_walmart_raw
UNION ALL SELECT 'REDUNDANT', 'currency', 'rows with value USD', SUM(currency = 'USD'), @total, 'If 100%: drop column, document "all prices in USD"' FROM stg_walmart_raw
UNION ALL SELECT 'REDUNDANT', 'ingredients', 'ingredients present where ingredients_full also present',
		  SUM(TRIM(ingredients) <> '' AND ingredients_full NOT IN ('','null')), @total, 'Keep ingredients_full only' FROM stg_walmart_raw;
 
 
/* ---------------------------------------------------------------------
   6. UNWANTED SPACES AND SPECIAL CHARACTERS
   --------------------------------------------------------------------- */          
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'SPACES', 'product_name', 'leading/trailing spaces', SUM(CHAR_LENGTH(product_name) <> CHAR_LENGTH(TRIM(product_name))), @total, 'TRIM()' FROM stg_walmart_raw
UNION ALL SELECT 'SPACES', 'brand', 'leading/trailing spaces', SUM(CHAR_LENGTH(brand) <> CHAR_LENGTH(TRIM(brand))), @total, 'TRIM()' FROM stg_walmart_raw
UNION ALL SELECT 'SPACES', 'seller', 'leading/trailing spaces', SUM(CHAR_LENGTH(seller) <> CHAR_LENGTH(TRIM(seller))), @total, 'TRIM()' FROM stg_walmart_raw
UNION ALL SELECT 'SPACES', 'category_name', 'leading/trailing spaces', SUM(CHAR_LENGTH(category_name) <> CHAR_LENGTH(TRIM(category_name))), @total, 'TRIM()' FROM stg_walmart_raw
UNION ALL SELECT 'SPACES', 'description', 'leading/trailing spaces', SUM(CHAR_LENGTH(description) <> CHAR_LENGTH(TRIM(description))), @total, 'TRIM()' FROM stg_walmart_raw
UNION ALL SELECT 'SPACES', 'product_name', 'double spaces inside text', SUM(product_name LIKE '%  %'), @total, 'Collapse repeated spaces to one' FROM stg_walmart_raw
UNION ALL SELECT 'SPACES', 'description', 'double spaces inside text', SUM(description  LIKE '%  %'), @total, 'Collapse repeated spaces to one' FROM stg_walmart_raw
UNION ALL SELECT 'SPECIAL_CHAR', 'product_name', 'contains non-ASCII characters (accents, symbols)',
          SUM(product_name <> CONVERT(product_name USING ascii)), @total, 'KEEP: valid characters, stored safely by utf8mb4' FROM stg_walmart_raw
UNION ALL SELECT 'SPECIAL_CHAR', 'seller', 'seller name contains masking blocks (U+2588)',
          SUM(INSTR(seller, CHAR(0xE29688 USING utf8mb4)) > 0), @total, 'Source anonymised sellers. Replace block merges with * (removing it would create fake-looking names)' FROM stg_walmart_raw
UNION ALL SELECT 'SPECIAL_CHAR', 'description', 'contains Unicode replacement char (U+FFFD)',
          SUM(INSTR(description, CHAR(0xEFBFBD USING utf8mb4)) > 0), @total, 'Strip replacement char via REPLACE' FROM stg_walmart_raw;


/* ---------------------------------------------------------------------
   7. BUSINESS RULES / VALID RANGES
   --------------------------------------------------------------------- */
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'RANGE', 'rating', 'outside 0 to 5', SUM(CAST(rating AS DECIMAL(3,1)) NOT BETWEEN 0 AND 5), @total, 'CHECK (rating BETWEEN 0 AND 5)' FROM stg_walmart_raw
UNION ALL SELECT 'RANGE', 'final_price', 'zero or negative price', SUM(CAST(final_price AS DECIMAL(12,2)) <= 0), @total, 'CHECK (final_price > 0)' FROM stg_walmart_raw
UNION ALL SELECT 'RANGE', 'initial_price', 'lower than final_price',
		  SUM(CAST(NULLIF(TRIM(initial_price),'') AS DECIMAL(12,2)) < CAST(final_price AS DECIMAL(12,2))), @total, 'CHECK (initial_price >= final_price)' FROM stg_walmart_raw
UNION ALL SELECT 'RANGE', 'discount', 'not equal to initial_price - final_price',
          SUM(ABS( (CAST(NULLIF(TRIM(initial_price),'') AS DECIMAL(12,2)) - CAST(final_price AS DECIMAL(12,2)))
                          - CAST(NULLIF(REPLACE(TRIM(discount),'$',''),'') AS DECIMAL(12,2)) ) > 0.01), @total, 'If 0: discount is trustworthy' FROM stg_walmart_raw
UNION ALL SELECT 'RANGE', 'review_count', 'rating given but 0 reviews',
		  SUM(CAST(review_count AS UNSIGNED) = 0 AND CAST(rating AS DECIMAL(3,1)) > 0), @total, 'Flag only' FROM stg_walmart_raw;


/* ---------------------------------------------------------------------
   8. JSON VALIDITY
   --------------------------------------------------------------------- */
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'JSON', 'specifications', 'invalid JSON', SUM(JSON_VALID(specifications) = 0), @total, 'Must be 0 before unpacking' FROM stg_walmart_raw
UNION ALL SELECT 'JSON', 'categories', 'invalid JSON', SUM(JSON_VALID(categories) = 0), @total, 'Must be 0 before unpacking' FROM stg_walmart_raw
UNION ALL SELECT 'JSON', 'colors', 'invalid JSON', SUM(JSON_VALID(colors) = 0), @total, 'Must be 0 before unpacking' FROM stg_walmart_raw
UNION ALL SELECT 'JSON', 'sizes', 'invalid JSON', SUM(JSON_VALID(sizes) = 0), @total, 'Must be 0 before unpacking' FROM stg_walmart_raw
UNION ALL SELECT 'JSON', 'rating_stars', 'invalid JSON', SUM(JSON_VALID(rating_stars) = 0), @total, 'Must be 0 before unpacking' FROM stg_walmart_raw
UNION ALL SELECT 'JSON', 'image_urls', 'invalid JSON', SUM(JSON_VALID(image_urls) = 0), @total, 'Must be 0 before unpacking' FROM stg_walmart_raw;


/* -----------------------------------
   9. DEEP CHECKS
   ----------------------------------- */
 
-- 9a. HTML codes left over from the website (&amp; should be &, &nbsp; a space ...)
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'HTML_ENTITY', 'product_name',   'contains HTML codes like &amp; &nbsp;', SUM(product_name   REGEXP '&[a-zA-Z]+;|&#[0-9]+;'), @total, 'Decode: &amp;->&  &quot;->"  &nbsp;->space  &reg;->®  etc.' FROM stg_walmart_raw
UNION ALL SELECT 'HTML_ENTITY', 'description',    'contains HTML codes like &amp; &nbsp;', SUM(description    REGEXP '&[a-zA-Z]+;|&#[0-9]+;'), @total, 'Decode same list' FROM stg_walmart_raw
UNION ALL SELECT 'HTML_ENTITY', 'specifications', 'contains HTML codes like &amp; &nbsp;', SUM(specifications REGEXP '&[a-zA-Z]+;|&#[0-9]+;'), @total, 'Decode same list' FROM stg_walmart_raw;
 
-- 9b. Same brand / seller written in different letter case
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'CASE', 'brand', 'same brand in different letter case (groups)', COUNT(*), @total, 'Keep the most frequent spelling for every product in the group'
          FROM (SELECT LOWER(TRIM(brand)) FROM stg_walmart_raw GROUP BY LOWER(TRIM(brand))
                HAVING COUNT(DISTINCT CAST(TRIM(brand) AS BINARY)) > 1) g
UNION ALL SELECT 'CASE', 'seller', 'same seller in different letter case (groups)', COUNT(*), @total, 'Keep the most frequent spelling for every product in the group'
          FROM (SELECT LOWER(TRIM(seller)) FROM stg_walmart_raw GROUP BY LOWER(TRIM(seller))
                HAVING COUNT(DISTINCT CAST(TRIM(seller) AS BINARY)) > 1) g;
 
-- 9c. Size of identifiers -> decides the data type in the DDL
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'DATA_TYPE', 'gtin', 'starts with 0 (lost if stored as a number)', SUM(gtin LIKE '0%'), @total, 'Store gtin as CHAR/VARCHAR, never BIGINT' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'product_id', 'bigger than INT max (2,147,483,647)', SUM(CAST(product_id AS UNSIGNED) > 2147483647), @total, 'product_id must be BIGINT' FROM stg_walmart_raw
UNION ALL SELECT 'DATA_TYPE', 'unit_price', 'has 3 decimal places (e.g. 0.615)', SUM(unit_price REGEXP '\\.[0-9]{3}$'), @total, 'unit_price DECIMAL(10,3), not (10,2)' FROM stg_walmart_raw;
 
-- 9d. Category: ID list and name list must have the same number of levels
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
SELECT 'CONSISTENCY', 'category_ids', 'number of IDs <> number of category names', 
       SUM(CHAR_LENGTH(category_ids) - CHAR_LENGTH(REPLACE(category_ids, ':', '')) <> JSON_LENGTH(categories)),
       @total, 'Do not trust IDs for these rows; map by name path instead' 
FROM stg_walmart_raw;
 
-- 9e. Category: same NAME used for different category IDs
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
SELECT 'CONSISTENCY', 'categories', 'same category name used by more than one category ID', COUNT(*), @total,
       'Category key = category ID; name is only a label'
FROM (
    SELECT jt.cat_name
    FROM stg_walmart_raw s
    JOIN JSON_TABLE(s.categories, '$[*]' COLUMNS (lvl FOR ORDINALITY, cat_name VARCHAR(255) PATH '$')) jt
    WHERE CHAR_LENGTH(s.category_ids) - CHAR_LENGTH(REPLACE(s.category_ids, ':', '')) = JSON_LENGTH(s.categories)
    GROUP BY jt.cat_name
    HAVING COUNT(DISTINCT SUBSTRING_INDEX(SUBSTRING_INDEX(s.category_ids, ':', jt.lvl + 1), ':', -1)) > 1
) x;
 
-- 9f. Inside the JSON lists: problems hidden at element level
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
SELECT 'JSON_ELEMENT', 'colors', 'products listing the same colour twice in different case (BLACK / Black)', COUNT(DISTINCT product_id), @total,
       'De-duplicate case-insensitively when unpacking'
FROM (SELECT s.product_id FROM stg_walmart_raw s
      JOIN JSON_TABLE(s.colors, '$[*]' COLUMNS (v VARCHAR(255) PATH '$')) jt
      GROUP BY s.product_id, LOWER(TRIM(jt.v)) HAVING COUNT(*) > 1) d
UNION ALL
SELECT 'JSON_ELEMENT', 'sizes', 'products listing the same size twice in different case (1X / 1x)', COUNT(DISTINCT product_id), @total,
       'De-duplicate case-insensitively when unpacking'
FROM (SELECT s.product_id FROM stg_walmart_raw s
      JOIN JSON_TABLE(s.sizes, '$[*]' COLUMNS (v VARCHAR(255) PATH '$')) jt
      GROUP BY s.product_id, LOWER(TRIM(jt.v)) HAVING COUNT(*) > 1) d
UNION ALL
SELECT 'JSON_ELEMENT', 'image_urls', 'products with the same image URL twice', COUNT(DISTINCT product_id), @total,
       'De-duplicate when unpacking'
FROM (SELECT s.product_id FROM stg_walmart_raw s
      JOIN JSON_TABLE(s.image_urls, '$[*]' COLUMNS (v VARCHAR(500) PATH '$')) jt
      GROUP BY s.product_id, jt.v HAVING COUNT(*) > 1) d
UNION ALL
SELECT 'JSON_ELEMENT', 'colors / sizes', 'values with double or edge spaces', COUNT(*), @total,
       'TRIM + collapse spaces when unpacking'
FROM (SELECT jt.v FROM stg_walmart_raw s JOIN JSON_TABLE(s.colors, '$[*]' COLUMNS (v VARCHAR(255) PATH '$')) jt
      WHERE jt.v LIKE '%  %' OR CHAR_LENGTH(jt.v) <> CHAR_LENGTH(TRIM(jt.v))
      UNION ALL
      SELECT jt.v FROM stg_walmart_raw s JOIN JSON_TABLE(s.sizes,  '$[*]' COLUMNS (v VARCHAR(255) PATH '$')) jt
      WHERE jt.v LIKE '%  %' OR CHAR_LENGTH(jt.v) <> CHAR_LENGTH(TRIM(jt.v))) d
UNION ALL
SELECT 'JSON_ELEMENT', 'specifications', 'spec values with double or edge spaces', COUNT(*), @total,
       'TRIM + collapse spaces when unpacking'
FROM stg_walmart_raw s
JOIN JSON_TABLE(s.specifications, '$[*]' COLUMNS (v VARCHAR(1000) PATH '$.value')) jt
WHERE jt.v LIKE '%  %' OR CHAR_LENGTH(jt.v) <> CHAR_LENGTH(TRIM(jt.v))
UNION ALL
SELECT 'JSON_ELEMENT', 'review_tags', 'tags NOT in the format "Name (count)"', COUNT(*), @total,
       'If 0: safe to split into tag_name + mention_count'
FROM stg_walmart_raw s
JOIN JSON_TABLE(s.review_tags, '$[*]' COLUMNS (v VARCHAR(255) PATH '$')) jt
WHERE jt.v NOT REGEXP '^.+ \\([0-9]+\\)$';

-- 9h. Values wrapped in double quotes, and double-encoded characters
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'FORMAT', 'main_image',   'URL wrapped in double quotes', SUM(main_image LIKE '"%"'), @total, 'Remove the quotes' FROM stg_walmart_raw
UNION ALL SELECT 'FORMAT', 'product_name', 'whole name wrapped in double quotes', SUM(TRIM(product_name) LIKE '"%"'), @total, 'Remove the outer quotes' FROM stg_walmart_raw
UNION ALL SELECT 'FORMAT', 'description',  'whole text wrapped in double quotes', SUM(TRIM(description) LIKE '"%"'), @total, 'Remove the outer quotes' FROM stg_walmart_raw
UNION ALL SELECT 'ENCODING', 'product_name', 'double-encoded characters',
                 SUM(INSTR(product_name, CONCAT(CHAR(0xC3A2 USING utf8mb4), CHAR(0xE282AC USING utf8mb4))) > 0), @total, 'Repair in fn_clean_text' FROM stg_walmart_raw
UNION ALL SELECT 'ENCODING', 'specifications', 'double-encoded characters',
                 SUM(INSTR(specifications, CONCAT(CHAR(0xC383 USING utf8mb4), CHAR(0xC2A8 USING utf8mb4))) > 0), @total, 'Repair when unpacking' FROM stg_walmart_raw;

-- 9g. Cross-column agreement (proves the data is internally consistent)
INSERT INTO dq_profile_log (check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'CONSISTENCY', 'rating_stars', 'sum of star counts <> review_count',
          SUM( COALESCE(JSON_EXTRACT(rating_stars,'$.five_stars'),0) + COALESCE(JSON_EXTRACT(rating_stars,'$.four_stars'),0)
			   + COALESCE(JSON_EXTRACT(rating_stars,'$.three_stars'),0) + COALESCE(JSON_EXTRACT(rating_stars,'$.two_stars'),0)
               + COALESCE(JSON_EXTRACT(rating_stars,'$.one_star'),0) <> CAST(review_count AS UNSIGNED) ),
                 @total, 'If 0: star breakdown is trustworthy. Missing star key = 0' FROM stg_walmart_raw
UNION ALL SELECT 'CONSISTENCY', 'unit / unit_price', 'one filled and the other blank',
          SUM((TRIM(unit) = '') <> (TRIM(unit_price) = '')), @total, 'If 0: they always come together' FROM stg_walmart_raw
UNION ALL SELECT 'CONSISTENCY', 'category_name', 'not equal to last item of categories list',
          SUM(category_name <> JSON_UNQUOTE(JSON_EXTRACT(categories, CONCAT('$[', JSON_LENGTH(categories) - 1, ']')))), @total, 'If 0: category_name is redundant (derivable)' FROM stg_walmart_raw
UNION ALL SELECT 'CONSISTENCY', 'root_category_name', 'not equal to first item of categories list',
          SUM(root_category_name <> JSON_UNQUOTE(JSON_EXTRACT(categories, '$[0]'))), @total, 'If 0: root_category_name is redundant (derivable)' FROM stg_walmart_raw
UNION ALL SELECT 'CONSISTENCY', 'url', 'does not contain the product_id',
          SUM(INSTR(url, product_id) = 0), @total, 'If 0: url is consistent with the key' FROM stg_walmart_raw;


/* =====================================================================
   RESULTS
   ===================================================================== */
 
-- Full report: every check, worst problems first
SELECT check_id, check_category, column_name, check_name, issue_count, issue_pct, action_planned
FROM dq_profile_log
WHERE check_stage = 'BEFORE_CLEAN'
ORDER BY issue_pct DESC, check_id;
 
-- Summary: problems found for checks per category
SELECT check_category,
       COUNT(*) AS checks_run,
       SUM(issue_count > 0) AS checks_with_issues
FROM dq_profile_log
WHERE check_stage = 'BEFORE_CLEAN'
GROUP BY check_category
ORDER BY checks_with_issues DESC;


/* =====================================================================
   MANUAL DATA CHECKS & VALUE INSPECTION
   ===================================================================== */
 
-- Check distinct return policy texts and counts
SELECT free_returns, COUNT(*) AS products FROM stg_walmart_raw GROUP BY free_returns ORDER BY products DESC;
 
-- Check all unit types and synonyms used
SELECT unit, COUNT(*) AS products FROM stg_walmart_raw GROUP BY unit ORDER BY products DESC;
 
-- Check values in delivery and pickup columns
SELECT available_for_delivery, available_for_pickup, COUNT(*) AS products
FROM stg_walmart_raw GROUP BY available_for_delivery, available_for_pickup;
 
-- Test decimal conversion on scientific notation prices
SELECT final_price AS raw_text, CAST(final_price AS DECIMAL(10,2)) AS real_price
FROM stg_walmart_raw WHERE final_price LIKE '%e+%' LIMIT 5;
 
-- Check repeated product names with multiple IDs and prices
SELECT product_name, brand, COUNT(*) AS listings,
       GROUP_CONCAT(product_id ORDER BY product_id) AS product_ids,
       GROUP_CONCAT(CAST(final_price AS DECIMAL(10,2)) ORDER BY product_id) AS prices
FROM stg_walmart_raw
GROUP BY product_name, brand
HAVING COUNT(*) > 1
ORDER BY listings DESC
LIMIT 10;

SELECT COUNT(*) FROM dq_profile_log;