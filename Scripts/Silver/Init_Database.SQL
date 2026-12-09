/*
===============================================================================
Script Purpose:
    This script creates the 'DataWarehouse' database and its three schemas:
    'bronze', 'silver' and 'gold'. If the database already exists, it is
    dropped and recreated.

Warning:
    Running this script permanently deletes the existing 'DataWarehouse'
    database and all of its data. Make sure you have a backup first.
===============================================================================
*/

USE master;
GO

-- Drop and recreate the 'DataWarehouse' database
IF EXISTS (SELECT 1 FROM sys.databases WHERE name = 'DataWarehouse')
BEGIN
    ALTER DATABASE DataWarehouse SET SINGLE_USER WITH ROLLBACK IMMEDIATE;
    DROP DATABASE DataWarehouse;
END;
GO

-- Create the 'DataWarehouse' database
CREATE DATABASE DataWarehouse;
GO

USE DataWarehouse;
GO

-- Create schemas
CREATE SCHEMA bronze;
GO

CREATE SCHEMA silver;
GO

CREATE SCHEMA gold;
GO
