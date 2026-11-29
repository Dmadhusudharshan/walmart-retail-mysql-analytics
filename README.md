# Walmart Retail Products Database & ETL Pipeline

End-to-end data profiling, automated text cleaning, nested JSON normalization, relational schema design, and query performance tuning in **MySQL 8.0**.

---

## Project Overview
Built a complete SQL-based data engineering and analytics pipeline for a raw Walmart retail product catalog containing mixed data types, HTML entities, UTF-8 encoding artifacts, and nested JSON arrays. Transformed raw staging records into a normalized **12-table 3NF relational schema** with automated quality assertions, pre-aggregated KPI tables, role-based access control, and `EXPLAIN ANALYZE` index benchmarks.

---

## Repository Structure
1. **`walmart db raw_staging_load & Data_profiling.sql`** — Raw staging table ingestion (`LOAD DATA LOCAL INFILE`) and 50+ pre-cleaning data quality checks logged into `dq_profile_log` (missing values, duplicates, scientific notation prices, HTML entities, JSON validity, and cross-column consistency).
2. **`Data cleaning walmart_db.sql`** — Custom deterministic text scrubber (`fn_clean_text`), case-standardization lookup maps (`map_brand_spelling`, `map_seller_spelling`), quarantine table (`stg_walmart_reject`) for rule violations, and 13 post-cleaning `AFTER_CLEAN` assertions with full row reconciliation (`etl_run_log`).
3. **`table creation (ddl), etl and validation scripts Walmart_db.sql`** — 12-table 3NF schema (`products`, `dim_brand`, `dim_seller`, `dim_category`, plus 8 normalized child tables), `JSON_TABLE` unpacking, category hierarchy exception handling, and 16 post-load relational validation checks.
4. **`walmart_db Views & Stored Procedures.sql`** — Recursive category path CTE (`vw_category_path`), 10 analytical reporting views, and 5 parameterized stored procedures (`sp_get_product_details`, `sp_search_products`, `sp_top_rated_products`, `sp_brand_summary`, `sp_products_by_tag`).
5. **`walmart db aggregates kpis, security, performance tuning.sql`** — Summary aggregation tables with refresh procedure (`sp_refresh_aggregates`), 10 business KPI queries, least-privilege database roles (`walmart_reader`, `walmart_etl`), and `EXPLAIN` / `EXPLAIN ANALYZE` index verification.

---

## Key Engineering Highlights
* **Zero-Loss Reconciliation:** Enforced strict row accounting (`Rows In = Clean Rows + Quarantined Rejects`) tracked in `etl_run_log`.
* **Nested JSON Unpacking:** Parsed nested JSON arrays (`colors`, `sizes`, `image_urls`, `specifications`, `tags`, `review_tags`, and `ingredients_full`) using `JSON_TABLE` and window functions (`ROW_NUMBER()`) for case-insensitive deduplication.
* **Query Optimization & Governance:** Verified composite and single-column index usage with `EXPLAIN ANALYZE` and separated read-only BI access (`powerbi_user`) from write ETL execution (`etl_user`).
