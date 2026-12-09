/*
===============================================================================
Script Purpose:
    This script checks the data quality of the 'silver' layer after running
    EXEC silver.load_silver. It checks for duplicate or NULL keys, extra
    spaces, invalid dates, wrong calculations, non-standard values, and
    keys that don't join between tables.

    Each check states what it should return. Investigate any check that
    returns something different.
===============================================================================
*/

-- =============================================================================
-- silver.crm_cust_info
-- =============================================================================

-- Duplicate or NULL customer IDs. Expectation: no rows
SELECT cst_id, COUNT(*) AS cnt
FROM silver.crm_cust_info
GROUP BY cst_id
HAVING COUNT(*) > 1 OR cst_id IS NULL;

-- Leading or trailing spaces in names. Expectation: no rows
SELECT cst_firstname, cst_lastname
FROM silver.crm_cust_info
WHERE cst_firstname != TRIM(cst_firstname)
   OR cst_lastname  != TRIM(cst_lastname);

-- Standardised values. Expectation: Single, Married, n/a
SELECT DISTINCT cst_marital_status FROM silver.crm_cust_info;

-- Standardised values. Expectation: Female, Male, n/a
SELECT DISTINCT cst_gndr FROM silver.crm_cust_info;

-- =============================================================================
-- silver.crm_prd_info
-- =============================================================================

-- Duplicate or NULL product IDs. Expectation: no rows
SELECT prd_id, COUNT(*) AS cnt
FROM silver.crm_prd_info
GROUP BY prd_id
HAVING COUNT(*) > 1 OR prd_id IS NULL;

-- Leading or trailing spaces in product names. Expectation: no rows
SELECT prd_nm
FROM silver.crm_prd_info
WHERE prd_nm != TRIM(prd_nm);

-- NULL or negative cost. Expectation: no rows
SELECT prd_id, prd_cost
FROM silver.crm_prd_info
WHERE prd_cost < 0 OR prd_cost IS NULL;

-- Standardised product lines. Expectation: Mountain, Road, Other Sales, Touring, n/a
SELECT DISTINCT prd_line FROM silver.crm_prd_info;

-- End date before start date. Expectation: no rows
SELECT prd_key, prd_start_dt, prd_end_dt
FROM silver.crm_prd_info
WHERE prd_end_dt < prd_start_dt;

-- More than one open (current) period per product. Expectation: no rows
SELECT prd_key, COUNT(*) AS open_periods
FROM silver.crm_prd_info
WHERE prd_end_dt IS NULL
GROUP BY prd_key
HAVING COUNT(*) > 1;

-- Gaps or overlaps between a product's periods. Expectation: no rows
-- (each end date should be the day before the next period starts)
SELECT *
FROM (
    SELECT prd_key, prd_start_dt, prd_end_dt,
           LEAD(prd_start_dt) OVER (PARTITION BY prd_key ORDER BY prd_start_dt) AS next_start
    FROM silver.crm_prd_info
) t
WHERE next_start IS NOT NULL
  AND DATEADD(DAY, 1, prd_end_dt) != next_start;

-- =============================================================================
-- silver.crm_sales_details
-- =============================================================================

-- BRONZE ONLY: invalid INT dates before cleaning.
-- This check can't run on silver, where the dates are already DATE type.
-- Expectation: shows the bad values that the silver load turned into NULL
SELECT sls_order_dt
FROM bronze.crm_sales_details
WHERE sls_order_dt <= 0
   OR LEN(sls_order_dt) != 8
   OR sls_order_dt > 20500101
   OR sls_order_dt < 19000101;

-- How many dates were invalid and became NULL. Expectation: a few, matching the bronze check above
SELECT
    SUM(CASE WHEN sls_order_dt IS NULL THEN 1 ELSE 0 END) AS null_order_dt,
    SUM(CASE WHEN sls_ship_dt  IS NULL THEN 1 ELSE 0 END) AS null_ship_dt,
    SUM(CASE WHEN sls_due_dt   IS NULL THEN 1 ELSE 0 END) AS null_due_dt
FROM silver.crm_sales_details;

-- Dates outside a sensible range. Expectation: no rows
SELECT *
FROM silver.crm_sales_details
WHERE sls_order_dt < '1900-01-01' OR sls_order_dt > '2050-01-01'
   OR sls_ship_dt  < '1900-01-01' OR sls_ship_dt  > '2050-01-01'
   OR sls_due_dt   < '1900-01-01' OR sls_due_dt   > '2050-01-01';

-- Order date after ship or due date. Expectation: no rows
SELECT *
FROM silver.crm_sales_details
WHERE sls_order_dt > sls_ship_dt
   OR sls_order_dt > sls_due_dt;

-- Sales must equal quantity * price, and none can be NULL, zero or negative
-- Expectation: no rows
SELECT sls_sales, sls_quantity, sls_price
FROM silver.crm_sales_details
WHERE sls_sales != sls_quantity * sls_price
   OR sls_sales    IS NULL OR sls_quantity IS NULL OR sls_price IS NULL
   OR sls_sales    <= 0    OR sls_quantity <= 0    OR sls_price <= 0
ORDER BY sls_sales, sls_quantity, sls_price;

-- The same product twice in one order. Expectation: no rows
SELECT sls_ord_num, sls_prd_key, COUNT(*) AS cnt
FROM silver.crm_sales_details
GROUP BY sls_ord_num, sls_prd_key
HAVING COUNT(*) > 1;

-- =============================================================================
-- silver.erp_cust_az12
-- =============================================================================

-- 'NAS' prefix still present. Expectation: no rows
SELECT cid
FROM silver.erp_cust_az12
WHERE cid LIKE 'NAS%';

-- Birth dates out of range. Expectation: no future dates
-- (very old dates may be real, so review them rather than treat them as errors)
SELECT bdate
FROM silver.erp_cust_az12
WHERE bdate < '1924-01-01' OR bdate > GETDATE();

-- Standardised gender. Expectation: Female, Male, N/a
SELECT DISTINCT gen FROM silver.erp_cust_az12;

-- =============================================================================
-- silver.erp_loc_a101
-- =============================================================================

-- '-' still present in customer IDs. Expectation: no rows
SELECT cid
FROM silver.erp_loc_a101
WHERE cid LIKE '%-%';

-- Standardised countries. Expectation: full names and 'n/a', no codes or blanks
SELECT DISTINCT cntry FROM silver.erp_loc_a101 ORDER BY cntry;

-- Leading or trailing spaces in country names. Expectation: no rows
SELECT DISTINCT cntry
FROM silver.erp_loc_a101
WHERE cntry != TRIM(cntry);

-- =============================================================================
-- silver.erp_px_cat_g1v2
-- =============================================================================

-- Unwanted spaces. Expectation: no rows
SELECT *
FROM silver.erp_px_cat_g1v2
WHERE cat != TRIM(cat) OR subcat != TRIM(subcat) OR maintenance != TRIM(maintenance);

-- Distinct values look clean. Expectation: Yes, No
SELECT DISTINCT maintenance FROM silver.erp_px_cat_g1v2;

-- =============================================================================
-- Cross-table checks: do the keys join between tables?
-- (NOT EXISTS is used instead of NOT IN, because NOT IN returns no rows
--  at all if the other table has a NULL key, which would hide problems)
-- =============================================================================

-- Sales for products missing from silver.crm_prd_info. Expectation: no rows
SELECT DISTINCT s.sls_prd_key
FROM silver.crm_sales_details s
WHERE NOT EXISTS (
    SELECT 1 FROM silver.crm_prd_info p WHERE p.prd_key = s.sls_prd_key
);

-- Sales for customers missing from silver.crm_cust_info. Expectation: no rows
SELECT DISTINCT s.sls_cust_id
FROM silver.crm_sales_details s
WHERE NOT EXISTS (
    SELECT 1 FROM silver.crm_cust_info c WHERE c.cst_id = s.sls_cust_id
);

-- Products whose category is missing from silver.erp_px_cat_g1v2.
-- Expectation: few or no rows (a product with no category is worth reviewing)
SELECT DISTINCT p.cat_id
FROM silver.crm_prd_info p
WHERE NOT EXISTS (
    SELECT 1 FROM silver.erp_px_cat_g1v2 c WHERE c.id = p.cat_id
);

-- ERP birth-date records that don't match a CRM customer. Expectation: no rows
SELECT e.cid
FROM silver.erp_cust_az12 e
WHERE NOT EXISTS (
    SELECT 1 FROM silver.crm_cust_info c WHERE c.cst_key = e.cid
);

-- ERP location records that don't match a CRM customer. Expectation: no rows
SELECT l.cid
FROM silver.erp_loc_a101 l
WHERE NOT EXISTS (
    SELECT 1 FROM silver.crm_cust_info c WHERE c.cst_key = l.cid
);
