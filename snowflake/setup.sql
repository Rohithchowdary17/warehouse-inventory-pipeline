-- One-time Snowflake setup for the warehouse inventory pipeline.
-- Run this as ACCOUNTADMIN (or a role that can create roles, warehouses and databases).
-- A free Snowflake trial is enough.

use role accountadmin;

-- 1) Compute: an extra-small warehouse that suspends itself after 60 seconds idle,
--    so a learning project costs almost nothing.
create warehouse if not exists inventory_wh
  warehouse_size = 'xsmall'
  auto_suspend = 60
  auto_resume = true
  initially_suspended = true;

-- 2) Storage: one database, one schema per layer.
create database if not exists inventory;
create schema if not exists inventory.raw;        -- data exactly as it arrived (all text)
create schema if not exists inventory.staging;    -- cleaned and typed (built by dbt)
create schema if not exists inventory.marts;      -- business-ready facts and dimensions (built by dbt)

-- 3) Access: a role for the pipeline, granted only what it needs.
create role if not exists transformer;
grant usage on warehouse inventory_wh to role transformer;
grant usage, create schema on database inventory to role transformer;
grant all on schema inventory.raw to role transformer;
grant all on schema inventory.staging to role transformer;
grant all on schema inventory.marts to role transformer;

-- Replace <your_user> with your Snowflake user name.
grant role transformer to user <your_user>;

-- 4) Loading: a CSV file format and an internal stage the loader PUTs files into.
use role transformer;
use warehouse inventory_wh;
use schema inventory.raw;

create or replace file format raw.csv_format
  type = csv
  skip_header = 1
  field_optionally_enclosed_by = '"'
  empty_field_as_null = true
  trim_space = false;          -- keep messy values as-is; staging cleans them

create stage if not exists raw.landing
  file_format = raw.csv_format
  comment = 'CSV files uploaded by scripts/load_raw.py';
