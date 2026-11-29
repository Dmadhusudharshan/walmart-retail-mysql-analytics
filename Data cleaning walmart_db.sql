/* ============================
   Data Cleaning and assigning
   ============================*/


USE walmart_db;

/* --------------------------
   step 1: ETL RUN LOG
   -------------------------- */
CREATE TABLE IF NOT EXISTS etl_run_log (
    run_id         INT AUTO_INCREMENT PRIMARY KEY,
    step_name      VARCHAR(100) NOT NULL,
    status         VARCHAR(30) NOT NULL,
    rows_in        INT NULL,
    rows_out       INT NULL,
    rows_rejected  INT NULL,
    started_at     DATETIME NOT NULL,
    finished_at    DATETIME NULL,
    run_by         VARCHAR(100) NOT NULL,
    notes          VARCHAR(500) NULL
);

INSERT INTO etl_run_log (step_name, status, started_at, run_by)
VALUES ('04_data_cleaning', 'RUNNING', NOW(), CURRENT_USER());
SET @run_id := LAST_INSERT_ID();



/* ---------------------------------------------------------------------
   STEP 2: REUSABLE TEXT CLEANER
   Takes any dirty text, scrubs out web codes (&amp;, &nbsp;), deletes 
   corrupt symbols (), cuts extra spaces, and returns clean text.
   --------------------------------------------------------------------- */
DROP FUNCTION IF EXISTS fn_clean_text;
 
DELIMITER $$
CREATE FUNCTION fn_clean_text(p_text LONGTEXT)
RETURNS LONGTEXT
DETERMINISTIC
NO SQL
BEGIN
    DECLARE v LONGTEXT;
    IF p_text IS NULL THEN
        RETURN NULL;
    END IF;

    SET v = p_text;
 
    -- broken-encoding character
    SET v = REPLACE(v, CHAR(0xEFBFBD USING utf8mb4), '');
    SET v = REPLACE(v, CONCAT(CHAR(0xC3A2 USING utf8mb4), CHAR(0xE282AC USING utf8mb4), CHAR(0xC29D USING utf8mb4)), '"');
    SET v = REPLACE(v, CONCAT(CHAR(0xC383 USING utf8mb4), CHAR(0xC2A8 USING utf8mb4)), CHAR(0xC3A8 USING utf8mb4));
 
    -- HTML codes found by profiling (from 9a)
    SET v = REPLACE(v, '&nbsp;', ' ');
    SET v = REPLACE(v, '&quot;', '"');
    SET v = REPLACE(v, '&#39;', '''');
    SET v = REPLACE(v, '&apos;', '''');
    SET v = REPLACE(v, '&lt;', '<');
    SET v = REPLACE(v, '&gt;', '>');
    SET v = REPLACE(v, '&shy;', '');
    SET v = REPLACE(v, '&reg;', CHAR(0xC2AE USING utf8mb4));
    SET v = REPLACE(v, '&trade;', CHAR(0xE284A2 USING utf8mb4));
    SET v = REPLACE(v, '&copy;', CHAR(0xC2A9 USING utf8mb4));
    SET v = REPLACE(v, '&deg;', CHAR(0xC2B0 USING utf8mb4));
    SET v = REPLACE(v, '&ordm;', CHAR(0xC2BA USING utf8mb4));
    SET v = REPLACE(v, '&eacute;', CHAR(0xC3A9 USING utf8mb4));
    SET v = REPLACE(v, '&amp;', '&');
 
    -- non-breaking space character (U+00A0) into normal space
    SET v = REPLACE(v, CHAR(0xC2A0 USING utf8mb4), ' ');
 
    -- many spaces/tabs/newlines converts into one space
    SET v = REGEXP_REPLACE(v, '[[:space:]]+', ' ');

    SET v = TRIM(v);
    RETURN NULLIF(v, '');
END$$
DELIMITER ;
 
-- test case
SELECT fn_clean_text('  Grain &amp; Grow&nbsp;&nbsp; Puffs   &reg; ') AS fn_clean_text_test;



/* -----------------------------------------------------------------------------
   STEP 3: FIX CASING & SPELLING
   Finds names written in different styles (like WestinTrends vs Westintrends)
   and creates a lookup dictionary to make them all match the most common one.
   ----------------------------------------------------------------------------- */
DROP TABLE IF EXISTS map_brand_spelling;
CREATE TABLE map_brand_spelling (
    brand_key          VARCHAR(150) NOT NULL PRIMARY KEY,
    brand_standard     VARCHAR(150) NOT NULL,
    spelling_variants  INT NOT NULL
);
 
INSERT INTO map_brand_spelling (brand_key, brand_standard, spelling_variants)
SELECT brand_key, CONVERT(spelling_bin USING utf8mb4), n_variants
FROM (
    SELECT brand_key, spelling_bin,
           ROW_NUMBER() OVER (PARTITION BY brand_key ORDER BY products DESC, is_all_caps, spelling_bin) AS rn,
           COUNT(*) OVER (PARTITION BY brand_key) AS n_variants
    FROM (
        SELECT LOWER(c.txt) AS brand_key, CAST(c.txt AS BINARY) AS spelling_bin, COUNT(*) AS products,
               MAX(CAST(c.txt AS BINARY) = CAST(UPPER(c.txt) AS BINARY)) AS is_all_caps
        FROM (SELECT fn_clean_text(brand) AS txt FROM stg_walmart_raw) c
        WHERE c.txt IS NOT NULL
        GROUP BY LOWER(c.txt), CAST(c.txt AS BINARY)
    ) v
) r
WHERE rn = 1;
 
DROP TABLE IF EXISTS map_seller_spelling;
CREATE TABLE map_seller_spelling (
    seller_key VARCHAR(150) NOT NULL PRIMARY KEY,
    seller_standard VARCHAR(150) NOT NULL,
    spelling_variants INT NOT NULL
);
 
INSERT INTO map_seller_spelling (seller_key, seller_standard, spelling_variants)
SELECT seller_key, CONVERT(spelling_bin USING utf8mb4), n_variants
FROM (
    SELECT seller_key, spelling_bin,
           ROW_NUMBER() OVER (PARTITION BY seller_key ORDER BY products DESC, is_all_caps, spelling_bin) AS rn,
           COUNT(*) OVER (PARTITION BY seller_key) AS n_variants
    FROM (
        SELECT LOWER(c.txt) AS seller_key, CAST(c.txt AS BINARY) AS spelling_bin, COUNT(*) AS products,
               MAX(CAST(c.txt AS BINARY) = CAST(UPPER(c.txt) AS BINARY)) AS is_all_caps
        FROM (SELECT fn_clean_text(seller) AS txt FROM stg_walmart_raw) c
        WHERE c.txt IS NOT NULL
        GROUP BY LOWER(c.txt), CAST(c.txt AS BINARY)
    ) v
) r
WHERE rn = 1;
 
-- check what is changed
SELECT 'brand'  AS map, brand_standard  AS kept_spelling, spelling_variants FROM map_brand_spelling  WHERE spelling_variants > 1
UNION ALL
SELECT 'seller', seller_standard, spelling_variants FROM map_seller_spelling WHERE spelling_variants > 1;



/* ----------------------------------------------------------------------------
   STEP 4: REJECT BAD DATA
   Finds broken rows (like letters where prices should be, broken JSON, 
   or duplicate products) and moves them into a quarantine table with a reason.
   ---------------------------------------------------------------------------- */
DROP TABLE IF EXISTS stg_walmart_reject;
CREATE TABLE stg_walmart_reject (
    reject_id      INT AUTO_INCREMENT PRIMARY KEY,
    run_id         INT NOT NULL,
    stg_row_id     INT NOT NULL,
    product_id_raw TEXT NULL,
    reject_reason  VARCHAR(200) NOT NULL,
    rejected_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
);
 
-- Rule violations
INSERT INTO stg_walmart_reject (run_id, stg_row_id, product_id_raw, reject_reason)
SELECT @run_id, stg_row_id, product_id, reason
FROM (
    SELECT stg_row_id, product_id,
        CASE
            WHEN TRIM(product_id) NOT REGEXP '^[0-9]+$' THEN 'product_id is not a whole number'
            WHEN fn_clean_text(product_name) IS NULL THEN 'product_name is blank'
            WHEN fn_clean_text(brand) IS NULL THEN 'brand is blank'
            WHEN fn_clean_text(seller) IS NULL THEN 'seller is blank'
            WHEN TRIM(final_price) NOT REGEXP '^[0-9]+(\\.[0-9]+)?([eE][+-]?[0-9]+)?$' THEN 'final_price is not a number'
            WHEN CAST(TRIM(final_price) AS DECIMAL(12,2)) <= 0 THEN 'final_price is zero or negative'
            WHEN NULLIF(TRIM(initial_price),'') IS NOT NULL
             AND TRIM(initial_price) NOT REGEXP '^[0-9]+(\\.[0-9]+)?$' THEN 'initial_price is not a number'
            WHEN CAST(NULLIF(TRIM(initial_price),'') AS DECIMAL(12,2))
               < CAST(TRIM(final_price) AS DECIMAL(12,2)) THEN 'initial_price lower than final_price'
            WHEN TRIM(rating) NOT REGEXP '^[0-9](\\.[0-9])?$' THEN 'rating is not a number with max 1 decimal'
            WHEN CAST(TRIM(rating) AS DECIMAL(2,1)) > 5 THEN 'rating above 5'
            WHEN TRIM(review_count) NOT REGEXP '^[0-9]+$' THEN 'review_count is not a whole number'
            WHEN LOWER(TRIM(available_for_delivery)) NOT IN ('true','false') THEN 'available_for_delivery is not true/false'
            WHEN LOWER(TRIM(available_for_pickup))   NOT IN ('true','false') THEN 'available_for_pickup is not true/false'
            WHEN TRIM(`timestamp`) NOT REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}' THEN 'timestamp does not start with a date'
            WHEN JSON_VALID(specifications) = 0 OR JSON_VALID(image_urls) = 0
              OR JSON_VALID(categories) = 0 OR JSON_VALID(colors) = 0
              OR JSON_VALID(sizes) = 0 OR JSON_VALID(review_tags) = 0
              OR JSON_VALID(rating_stars) = 0 THEN 'invalid JSON in a list column'
            ELSE NULL
        END AS reason
    FROM stg_walmart_raw
) chk
WHERE reason IS NOT NULL;
 
-- Duplicates: same product_id more than once
INSERT INTO stg_walmart_reject (run_id, stg_row_id, product_id_raw, reject_reason)
SELECT @run_id, stg_row_id, product_id, 'duplicate product_id (older copy)'
FROM (
    SELECT stg_row_id, product_id,
           ROW_NUMBER() OVER (PARTITION BY TRIM(product_id) ORDER BY LEFT(TRIM(`timestamp`),10) DESC, stg_row_id DESC) AS rn
    FROM stg_walmart_raw
    WHERE stg_row_id NOT IN (SELECT stg_row_id FROM stg_walmart_reject)
) d
WHERE rn > 1;



/* -----------------------------------------------------------------------
   STEP 5: THE CLEAN TABLE BLUEPRINT
   Creates the destination table with strict data types, no junk columns, 
   and built-in safety rules (CHECK constraints) so bad data cannot enter.
   ----------------------------------------------------------------------- */
DROP TABLE IF EXISTS stg_walmart_clean;
CREATE TABLE stg_walmart_clean (
    product_id              BIGINT UNSIGNED NOT NULL,
    gtin                    VARCHAR(14) NULL,
    product_name            VARCHAR(255) NOT NULL,
    brand                   VARCHAR(150) NOT NULL,
    seller                  VARCHAR(150) NOT NULL,
    description             TEXT NULL,
    final_price             DECIMAL(10,2) NOT NULL,
    initial_price           DECIMAL(10,2) NOT NULL,
    discount_amount         DECIMAL(10,2) NOT NULL,
    rating                  DECIMAL(2,1) NOT NULL,
    review_count            INT UNSIGNED NOT NULL,
    five_star_count         INT UNSIGNED NOT NULL,
    four_star_count         INT UNSIGNED NOT NULL,
    three_star_count        INT UNSIGNED NOT NULL,
    two_star_count          INT UNSIGNED NOT NULL,
    one_star_count          INT UNSIGNED NOT NULL,
    available_for_delivery  TINYINT(1) NOT NULL,
    available_for_pickup    TINYINT(1) NOT NULL,
    return_policy           VARCHAR(50) NULL,
    return_days             SMALLINT UNSIGNED NULL,
    unit                    VARCHAR(10) NULL,
    unit_price              DECIMAL(10,3) NULL,
    root_category_name      VARCHAR(100) NOT NULL,
    category_name           VARCHAR(100) NOT NULL,
    category_ids            VARCHAR(255) NOT NULL,
    categories              JSON NOT NULL,
    specifications          JSON NOT NULL,
    colors                  JSON NOT NULL,
    sizes                   JSON NOT NULL,
    image_urls              JSON NOT NULL,
    review_tags             JSON NOT NULL,
    tags                    JSON NULL,
    ingredients_full        JSON NULL,
    main_image              VARCHAR(500) NOT NULL,
    product_url             VARCHAR(500) NOT NULL,
    snapshot_date           DATE NOT NULL,
    -- audit columns
    source_stg_row_id       INT NOT NULL,
    run_id                  INT NOT NULL,
    cleaned_at              DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
 
    CONSTRAINT pk_stg_clean PRIMARY KEY (product_id),
    CONSTRAINT chk_clean_final_price CHECK (final_price > 0),
    CONSTRAINT chk_clean_initial_price CHECK (initial_price >= final_price),
    CONSTRAINT chk_clean_discount CHECK (discount_amount = initial_price - final_price),
    CONSTRAINT chk_clean_rating CHECK (rating BETWEEN 0 AND 5),
    CONSTRAINT chk_clean_stars CHECK (five_star_count + four_star_count + three_star_count + two_star_count + one_star_count = review_count),
    CONSTRAINT chk_clean_delivery CHECK (available_for_delivery IN (0,1)),
    CONSTRAINT chk_clean_pickup CHECK (available_for_pickup  IN (0,1)),
    CONSTRAINT chk_clean_return_days CHECK (return_days IS NULL OR return_days > 0),
    CONSTRAINT chk_clean_unit_pair CHECK ((unit IS NULL) = (unit_price IS NULL)),
    CONSTRAINT chk_clean_gtin CHECK (gtin IS NULL OR gtin REGEXP '^[0-9]+$')
);



/* --------------------------------------------------------------------------
   STEP 6: LOAD CLEAN DATA
   Takes the validated rows from staging, applies all formatting fixes 
   (text cleaning, spelling swaps, number casting), and loads the clean table.
   -------------------------------------------------------------------------- */
INSERT INTO stg_walmart_clean (
    product_id, gtin, product_name, brand, seller, description,
    final_price, initial_price, discount_amount,
    rating, review_count,
    five_star_count, four_star_count, three_star_count, two_star_count, one_star_count,
    available_for_delivery, available_for_pickup,
    return_policy, return_days, unit, unit_price,
    root_category_name, category_name, category_ids, categories,
    specifications, colors, sizes, image_urls, review_tags, tags, ingredients_full,
    main_image, product_url, snapshot_date,
    source_stg_row_id, run_id
)
SELECT
    CAST(TRIM(r.product_id) AS UNSIGNED),
    NULLIF(TRIM(r.gtin), ''),
    fn_clean_text(CASE WHEN TRIM(r.product_name) LIKE '"%"'
                   THEN SUBSTRING(TRIM(r.product_name), 2, CHAR_LENGTH(TRIM(r.product_name)) - 2)
                   ELSE r.product_name END),
	mb.brand_standard,
    REPLACE(ms.seller_standard, CHAR(0xE29688 USING utf8mb4), '*'),
    fn_clean_text(CASE WHEN TRIM(r.description) LIKE '"%"'
                   THEN SUBSTRING(TRIM(r.description), 2, CHAR_LENGTH(TRIM(r.description)) - 2)
                   ELSE r.description END),
                   
    -- PRICES
    CAST(TRIM(r.final_price) AS DECIMAL(10,2)),
    COALESCE(CAST(NULLIF(TRIM(r.initial_price),'') AS DECIMAL(10,2)),
             CAST(TRIM(r.final_price) AS DECIMAL(10,2))),
    COALESCE(CAST(NULLIF(REPLACE(TRIM(r.discount),'$',''),'') AS DECIMAL(10,2)),0.00),
 
    -- RATINGS
    CAST(TRIM(r.rating) AS DECIMAL(2,1)),
    CAST(TRIM(r.review_count) AS UNSIGNED),
    COALESCE(CAST(JSON_EXTRACT(r.rating_stars, '$.five_stars')  AS UNSIGNED), 0),
    COALESCE(CAST(JSON_EXTRACT(r.rating_stars, '$.four_stars')  AS UNSIGNED), 0),
    COALESCE(CAST(JSON_EXTRACT(r.rating_stars, '$.three_stars') AS UNSIGNED), 0),
    COALESCE(CAST(JSON_EXTRACT(r.rating_stars, '$.two_stars')   AS UNSIGNED), 0),
    COALESCE(CAST(JSON_EXTRACT(r.rating_stars, '$.one_star')    AS UNSIGNED), 0),
 
    -- YES / NO
    CASE LOWER(TRIM(r.available_for_delivery)) WHEN 'true' THEN 1 WHEN 'false' THEN 0 END,
    CASE LOWER(TRIM(r.available_for_pickup))   WHEN 'true' THEN 1 WHEN 'false' THEN 0 END,
 
    -- RETURNS: keep the text, and pull the number out only when the pattern is exact
    fn_clean_text(r.free_returns),
    CASE WHEN TRIM(r.free_returns) REGEXP '^Free [0-9]+-day returns$'
         THEN CAST(REGEXP_SUBSTR(r.free_returns, '[0-9]+') AS UNSIGNED)
    END,
 
    -- UNIT
    CASE WHEN LOWER(TRIM(r.unit)) = 'ounces' THEN 'oz'
         ELSE NULLIF(LOWER(TRIM(r.unit)), '')
    END,
    CAST(NULLIF(TRIM(r.unit_price), '') AS DECIMAL(10,3)),
 
    -- CATEGORY
    fn_clean_text(r.root_category_name),
    fn_clean_text(r.category_name),
    TRIM(r.category_ids),
    r.categories,
 
    -- JSON LISTS (copied as-is; values cleaned during unpacking)
    r.specifications,
    r.colors,
    r.sizes,
    r.image_urls,
    r.review_tags,
    CASE WHEN TRIM(r.tags) IN ('', 'null', '[]') THEN NULL ELSE r.tags END,
    CASE WHEN TRIM(r.ingredients_full) IN ('', 'null', '[]') THEN NULL ELSE r.ingredients_full END,
 
	TRIM(BOTH '"' FROM TRIM(r.main_image)),
    TRIM(r.url),
    STR_TO_DATE(LEFT(TRIM(r.`timestamp`), 10), '%Y-%m-%d'),
    
    r.stg_row_id,
    @run_id
FROM stg_walmart_raw r
JOIN map_brand_spelling  mb ON mb.brand_key = LOWER(fn_clean_text(r.brand))
JOIN map_seller_spelling ms ON ms.seller_key = LOWER(fn_clean_text(r.seller))
WHERE r.stg_row_id NOT IN (SELECT stg_row_id FROM stg_walmart_reject);



/* --------------------------------------------------------------
   STEP 7: COUNT CHECK & CLOSE LOG
   Checks that no rows disappeared (Rows In = Clean + Rejected).
   If the math balances, it stamps the run as SUCCESS.
   -------------------------------------------------------------- */
SET @rows_in := (SELECT COUNT(*) FROM stg_walmart_raw);
SET @rows_out := (SELECT COUNT(*) FROM stg_walmart_clean);
SET @rows_rej := (SELECT COUNT(*) FROM stg_walmart_reject);
 
UPDATE etl_run_log
SET rows_in = @rows_in,
    rows_out = @rows_out,
    rows_rejected = @rows_rej,
    status = IF(@rows_in = @rows_out + @rows_rej, 'SUCCESS', 'FAILED_RECONCILIATION'),
    finished_at = NOW(),
    notes = CONCAT('clean=', @rows_out, ', rejected=', @rows_rej)
WHERE run_id = @run_id;
 
SELECT run_id, step_name, status, rows_in, rows_out, rows_rejected, started_at, finished_at
FROM etl_run_log
WHERE run_id = @run_id;
 
SELECT * FROM stg_walmart_reject;



/* --------------------------------------------------------------------
   STEP 8: THE QUALITY INSPECTION (ASSERTIONS)
   Runs 13 strict tests on the clean table. Every single check must 
   find 0 issues. If any check finds even 1 issue, it gets flagged.
   -------------------------------------------------------------------- */
DELETE FROM dq_profile_log WHERE check_id > 0 AND check_stage = 'AFTER_CLEAN';
SET @clean_total := @rows_out;
 
INSERT INTO dq_profile_log (check_stage, check_category, column_name, check_name, issue_count, total_rows, action_planned)
          SELECT 'AFTER_CLEAN','RECONCILE', '(all rows)', 'raw rows not accounted for (clean + rejected)', @rows_in - @rows_out - @rows_rej, @rows_in, 'Must be 0'
UNION ALL SELECT 'AFTER_CLEAN','DUPLICATE', 'product_id', 'duplicate product_id',
                 COUNT(*) - COUNT(DISTINCT product_id), @clean_total, 'Must be 0' FROM stg_walmart_clean
UNION ALL SELECT 'AFTER_CLEAN','DATA_TYPE', 'final_price', 'converted price differs from raw value by 0.005 or more',
                 SUM(ABS(c.final_price - (TRIM(r.final_price) + 0)) >= 0.005), @clean_total,
                 'Must be 0 (checks the CAST with a 2nd, independent conversion)'
                 FROM stg_walmart_clean c JOIN stg_walmart_raw r ON r.stg_row_id = c.source_stg_row_id
UNION ALL SELECT 'AFTER_CLEAN','DATA_TYPE', 'discount_amount', 'raw discount text not equal to cleaned value',
                 SUM(TRIM(r.discount) <> '' AND c.discount_amount <> CAST(REPLACE(TRIM(r.discount),'$','') AS DECIMAL(10,2))), @clean_total, 'Must be 0'
                 FROM stg_walmart_clean c JOIN stg_walmart_raw r ON r.stg_row_id = c.source_stg_row_id
UNION ALL SELECT 'AFTER_CLEAN','SPACES', 'product_name / brand / seller / description', 'edge or double spaces left',
                 SUM(  CHAR_LENGTH(product_name) <> CHAR_LENGTH(TRIM(product_name)) OR product_name LIKE '%  %'
                    OR CHAR_LENGTH(brand) <> CHAR_LENGTH(TRIM(brand)) OR brand LIKE '%  %'
                    OR CHAR_LENGTH(seller) <> CHAR_LENGTH(TRIM(seller)) OR seller LIKE '%  %'
                    OR CHAR_LENGTH(description) <> CHAR_LENGTH(TRIM(description)) OR description  LIKE '%  %'),
                 @clean_total, 'Must be 0' FROM stg_walmart_clean
UNION ALL SELECT 'AFTER_CLEAN','HTML_ENTITY', 'product_name / description', 'HTML codes left',
                 SUM(product_name REGEXP '&[a-zA-Z]+;|&#[0-9]+;' OR description REGEXP '&[a-zA-Z]+;|&#[0-9]+;'),
                 @clean_total, 'Must be 0' FROM stg_walmart_clean
UNION ALL SELECT 'AFTER_CLEAN','SPECIAL_CHAR','description', 'broken character � left',
                 SUM(INSTR(description, CHAR(0xEFBFBD USING utf8mb4)) > 0), @clean_total, 'Must be 0' FROM stg_walmart_clean
UNION ALL SELECT 'AFTER_CLEAN','CASE', 'brand', 'brand spelled in more than one letter case (groups)',
                 COUNT(*), @clean_total, 'Must be 0'
                 FROM (SELECT LOWER(brand) FROM stg_walmart_clean GROUP BY LOWER(brand)
                       HAVING COUNT(DISTINCT CAST(brand AS BINARY)) > 1) g
UNION ALL SELECT 'AFTER_CLEAN','CASE', 'seller', 'seller spelled in more than one letter case (groups)',
                 COUNT(*), @clean_total, 'Must be 0'
                 FROM (SELECT LOWER(seller) FROM stg_walmart_clean GROUP BY LOWER(seller)
                       HAVING COUNT(DISTINCT CAST(seller AS BINARY)) > 1) g
UNION ALL SELECT 'AFTER_CLEAN','FORMAT', 'unit', 'synonym ounces left',
                 SUM(unit = 'ounces'), @clean_total, 'Must be 0' FROM stg_walmart_clean
UNION ALL SELECT 'AFTER_CLEAN','FORMAT', 'return_days', 'policy says "Free N-day returns" but return_days is NULL',
                 SUM(return_policy LIKE 'Free %-day returns' AND return_days IS NULL), @clean_total, 'Must be 0' FROM stg_walmart_clean
UNION ALL SELECT 'AFTER_CLEAN','MISSING', 'tags / ingredients_full', 'JSON null stored instead of real NULL',
                 SUM(JSON_TYPE(tags) = 'NULL' OR JSON_TYPE(ingredients_full) = 'NULL'), @clean_total, 'Must be 0' FROM stg_walmart_clean
UNION ALL SELECT 'AFTER_CLEAN','MISSING', 'initial_price / discount_amount', 'NULL left after filling',
                 SUM(initial_price IS NULL OR discount_amount IS NULL), @clean_total, 'Must be 0' FROM stg_walmart_clean;
 
-- checking for failures rows to fix (if found any)
SELECT check_category, column_name, check_name, issue_count
FROM dq_profile_log
WHERE check_stage = 'AFTER_CLEAN' AND issue_count <> 0;
 
-- Full AFTER_CLEAN list
SELECT check_category, column_name, check_name, issue_count, total_rows
FROM dq_profile_log
WHERE check_stage = 'AFTER_CLEAN'
ORDER BY check_id;



/* --------------------------------------------------------------------
   STEP 9: SPOT-CHECK THE RESULTS
   Runs quick sample queries to visually inspect raw values next to 
   cleaned values, proving that formatting and spelling fixes worked.
   -------------------------------------------------------------------- */
-- Before vs after for the main fixes, side by side
SELECT r.final_price AS raw_final_price, c.final_price,
       r.initial_price AS raw_initial_price, c.initial_price,
       r.discount AS raw_discount, c.discount_amount,
       r.free_returns AS raw_returns, c.return_days,
       r.available_for_delivery AS raw_delivery, c.available_for_delivery,
       r.`timestamp` AS raw_timestamp, c.snapshot_date
FROM stg_walmart_clean c
JOIN stg_walmart_raw  r ON r.stg_row_id = c.source_stg_row_id
LIMIT 10;
 
-- Brand / seller spelling changes actually applied
SELECT DISTINCT TRIM(r.brand) AS raw_brand, c.brand AS clean_brand
FROM stg_walmart_clean c JOIN stg_walmart_raw r ON r.stg_row_id = c.source_stg_row_id
WHERE CAST(TRIM(r.brand) AS BINARY) <> CAST(c.brand AS BINARY);
 
SELECT DISTINCT r.seller AS raw_seller, c.seller AS clean_seller
FROM stg_walmart_clean c JOIN stg_walmart_raw r ON r.stg_row_id = c.source_stg_row_id
WHERE CAST(r.seller AS BINARY) <> CAST(c.seller AS BINARY);



-- For CLEANED CSV DELIVERABLE
SELECT * FROM stg_walmart_clean;