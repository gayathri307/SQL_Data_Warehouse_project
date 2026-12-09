/*
===============================================================================
Script Purpose:
    This stored procedure loads data from the 'bronze' schema into the
    'silver' schema. For each table it truncates the silver table, then
    inserts cleansed and standardised data from bronze.

Usage:
    EXEC silver.load_silver;
===============================================================================
*/

 CREATE OR ALTER PROCEDURE silver.load_silver AS
 BEGIN
 DECLARE @start_time DATETIME, @end_time DATETIME, @batch_start_time DATETIME, @batch_end_time DATETIME;
 BEGIN TRY
 SET @batch_start_time = GETDATE()
 PRINT '===================================='
 PRINT 'loading silver Layer'
 PRINT '====================================='

 SET @start_time = GETDATE()
 PRINT('truncate table  silver.crm_cust_info')
 TRUNCATE TABLE silver.crm_cust_info
 PRINT('>> insert into silver.crm_cust_info')
 INSERT INTO silver.crm_cust_info (
            cst_id,
            cst_key,
            cst_firstname,
            cst_lastname,
            cst_marital_status,
            cst_gndr,
            cst_create_date
        )
        SELECT
            cst_id,
            cst_key,
            TRIM(cst_firstname) AS cst_firstname,            -- remove leading/trailing spaces
            TRIM(cst_lastname)  AS cst_lastname,
            CASE UPPER(TRIM(cst_material_status))             -- expand codes to readable values
                WHEN 'S' THEN 'Single'
                WHEN 'M' THEN 'Married'
                ELSE 'n/a'
            END AS cst_marital_status,
            CASE UPPER(TRIM(cst_gndr))
                WHEN 'F' THEN 'Female'
                WHEN 'M' THEN 'Male'
                ELSE 'n/a'
            END AS cst_gndr,
            cst_create_date
        FROM (
            -- Number each customer's rows, newest first, so we can keep only the latest
            SELECT *,
                   ROW_NUMBER() OVER (PARTITION BY cst_id ORDER BY cst_create_date DESC) AS flag_last
            FROM bronze.crm_cust_info
            WHERE cst_id IS NOT NULL                         -- drop rows with no customer ID
        ) t
        WHERE flag_last = 1;
 SET @end_time = GETDATE()
 PRINT('>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + 'seconds')
 PRINT '-------------------------------'
 SET @start_time = GETDATE()
PRINT('>>truncate table  silver.crm_prd_info')
TRUNCATE TABLE silver.crm_prd_info
PRINT('>>insert into silver.crm_prd_info')
INSERT INTO silver.crm_prd_info(
prd_id,
prd_nm,
prd_start_dt,
prd_cost,
cat_id,
prd_key,
prd_line,
prd_end_dt
)
SELECT
prd_id, prd_nm,
CAST(prd_start_dt AS DATE) AS prd_start_dt,
ISNULL(prd_cost, 0) AS prd_cost,
REPLACE(SUBSTRING(prd_key, 1, 5), '-', '_') AS cat_id,
SUBSTRING(prd_key, 7, LEN(prd_key)) AS prd_key,
CASE UPPER(TRIM(prd_line))
WHEN 'M' THEN 'Mountain'
WHEN 'R' THEN 'Road'
WHEN 'S' THEN 'Other Sales'
WHEN 'T' THEN 'Touring'
ELSE 'n/a'
END AS prd_line,
CAST(
    COALESCE(
        DATEADD(DAY, -1, LEAD(prd_start_dt) OVER (PARTITION BY prd_key ORDER BY prd_start_dt)),
        CASE WHEN prd_end_dt >= prd_start_dt THEN prd_end_dt END
    ) AS DATE
) AS prd_end_dt
FROM Bronze.crm_prd_info
 SET @end_time = GETDATE()
 PRINT('>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + 'seconds')
 PRINT '-------------------------------'
 SET @start_time = GETDATE()
PRINT('>>truncate table silver.crm_sales_details')
TRUNCATE TABLE silver.crm_sales_details
PRINT('>>insert into silver.crm_sales_details')
INSERT INTO silver.crm_sales_details
([sls_ord_num],
	[sls_prd_key],
	[sls_cust_id],
	[sls_order_dt],
	[sls_ship_dt],
	[sls_due_dt],
	[sls_sales],
	[sls_quantity],
	[sls_price])
SELECT sls_ord_num
,sls_prd_key
,sls_cust_id,
CASE WHEN sls_order_dt = 0 OR LEN(sls_order_dt) != 8 THEN NULL
ELSE CAST(CAST(sls_order_dt AS NVARCHAR) AS DATE) END AS sls_order_dt,
CASE WHEN sls_ship_dt = 0 OR LEN(sls_ship_dt) != 8 THEN NULL
ELSE CAST(CAST(sls_ship_dt AS NVARCHAR) AS DATE) END AS sls_ship_dt,
CASE WHEN sls_due_dt = 0 OR LEN(sls_due_dt) != 8 THEN NULL
ELSE CAST(CAST(sls_due_dt AS NVARCHAR) AS DATE) END AS sls_due_dt,
CASE WHEN sls_sales IS NULL OR sls_sales <= 0 OR sls_sales != sls_quantity * ABS(sls_price)
      THEN sls_quantity * ABS(sls_price)
	  ELSE sls_sales
	  END AS sls_sales,
sls_quantity,
CASE WHEN sls_price IS NULL OR sls_price <= 0
THEN sls_sales / NULLIF(sls_quantity, 0)
ELSE sls_price
END AS sls_price
FROM bronze.crm_sales_details
 SET @end_time = GETDATE()
 PRINT('>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + 'seconds')
 PRINT '-------------------------------'
 SET @start_time = GETDATE()
PRINT('>> truncate table silver.erp_cust_az12')
TRUNCATE TABLE silver.erp_cust_az12
PRINT('>>insert into silver.erp_cust_az12')
INSERT INTO silver.erp_cust_az12(
cid, gen, bdate
)
SELECT
CASE WHEN UPPER(TRIM(cid)) LIKE 'NAS%' THEN SUBSTRING(cid, 4, LEN(cid))
ELSE cid
END AS cid,
CASE WHEN UPPER(TRIM(gen)) IN ('F', 'FEMALE') THEN 'Female'
	WHEN UPPER(TRIM(gen)) IN ('M', 'MALE') THEN 'Male'
	ELSE 'N/a'
END AS gen,
CASE WHEN bdate > GETDATE()
THEN NULL
ELSE bdate END AS bdate
FROM [Bronze].[erp_cust_az12]

 SET @end_time = GETDATE()
 PRINT('>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + 'seconds')
 PRINT '-------------------------------'
 SET @start_time = GETDATE()
PRINT('>> truncate table silver.erp_loc_a101')
TRUNCATE TABLE silver.erp_loc_a101
PRINT('>> insert into silver.erp_loc_a101')
INSERT INTO silver.erp_loc_a101(
cid, cntry)
SELECT REPLACE(cid, '-', '') cid, CASE WHEN UPPER(TRIM(cntry)) IN ('USA', 'US') THEN 'United States'
            WHEN UPPER(TRIM(cntry)) = 'DE' THEN 'Germany'
			WHEN UPPER(TRIM(cntry)) = '' OR cntry IS NULL THEN 'n/a'
			ELSE cntry END AS cntry
			FROM bronze.erp_loc_a101
 SET @end_time = GETDATE()
 PRINT('>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + 'seconds')
 PRINT '-------------------------------'
 SET @start_time = GETDATE()
PRINT('>>Truncate table Silver.erp_px_cat_g1v2')
TRUNCATE TABLE Silver.erp_px_cat_g1v2
PRINT('>> insert into Silver.erp_px_cat_g1v2 ')
INSERT INTO Silver.erp_px_cat_g1v2
(id, cat, subcat, maintenance)
SELECT * FROM Bronze.erp_px_cat_g1v2
 SET @end_time = GETDATE()
 PRINT('>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + 'seconds')
 PRINT '-------------------------------'
SET @batch_end_time = GETDATE()
PRINT '========================='
PRINT 'Loading silver layer is completed'
 PRINT('>> Load Duration: ' + CAST(DATEDIFF(SECOND, @batch_start_time, @batch_end_time) AS NVARCHAR) + 'seconds')
PRINT '========================='
END TRY
BEGIN CATCH
PRINT '=================='
PRINT 'ERROR OCCURED DURING LOADING SILVER'
PRINT 'Error message' + ERROR_MESSAGE()
PRINT 'Error message' + CAST(ERROR_NUMBER() AS NVARCHAR)
PRINT 'Error message' + CAST(ERROR_STATE() AS NVARCHAR)
END CATCH
END
GO

EXEC silver.load_silver
