# Warehouse Inventory Pipeline

An end-to-end data pipeline for a business that ships products from three fulfillment centers.
It loads the daily exports of a warehouse management system, cleans and tests them in dbt,
and builds the tables that operations teams use to answer:

- **What should we reorder today**, and which SKUs will run out before a new delivery can arrive?
- **Are we shipping on time**, and how much revenue do stockouts cost us?
- **Which suppliers are reliable**, and how far is their real lead time from the one they quote?

**Stack:** Python · SQL · dbt · Snowflake · Airflow (DuckDB for local development)

Built and tested end to end on Snowflake: all 102 models and checks pass.

## Architecture

```mermaid
flowchart LR
    A[WMS exports<br/>10 CSV files] -->|load_raw.py| B[(RAW<br/>text, as received)]
    B -->|dbt staging| C[(STAGING<br/>cleaned and typed)]
    C -->|dbt marts| D[(MARTS<br/>facts, dimensions, reports)]
    D --> E[Dashboard / analysts]
    F[Airflow, daily 06:00] -.runs.-> A & B & C & D
```

## Screenshots

**The models in Snowflake.** dbt built every table in the MARTS schema, owned by the pipeline's own role.

![Tables in the Snowflake MARTS schema](docs/images/snowflake_marts_tables.png)

**Snowflake query history.** dbt creating the tables and running the data quality checks.

![Snowflake query history showing dbt runs](docs/images/snowflake_query_history.png)

**dbt lineage graph.** How data flows from the raw files (green) through staging to the reports.

![dbt lineage graph](docs/images/dbt_lineage_graph.png)

[Explore the live dbt docs and lineage graph](https://rohithchowdary17.github.io/warehouse-inventory-pipeline/)

| Layer | What happens there |
|---|---|
| **Raw** | Files are loaded exactly as they arrive, every column as text, with the file name and load time. Nothing is lost, and every later step can be rebuilt from here. |
| **Staging** | One model per source table. Types are applied, SKU codes standardized, duplicate export rows removed, bad rows dropped. |
| **Marts** | Facts and dimensions for analysis, plus three report tables that answer the questions above. |

## What the data looks like

`data_generator/generate_data.py` simulates 180 days of operations day by day, so the numbers
hang together: orders take stock off the shelf, purchase orders go out when stock falls to the
reorder point, and suppliers deliver after a lead time, sometimes late or short.

| Table | Rows | Notes |
|---|---:|---|
| sales_orders | 22,106 | web, marketplace and wholesale orders |
| sales_order_lines | 37,945 | includes deliberate problems, see below |
| shipments | 21,926 | 4 carriers, promised and delivered dates |
| purchase_orders / lines | 1,391 / 1,620 | sent to 12 suppliers |
| po_receipts | 1,484 | includes short and late deliveries |
| inventory_movements | 40,027 | the stock ledger |
| products, suppliers, warehouses | 200 / 12 / 3 | |

Like real exports, the data contains problems the pipeline has to handle:
duplicate rows from re-sent files, SKU codes with spaces and lower case, shipments with no carrier,
and order lines with a quantity of zero.

## Models

| Model | Grain | Used for |
|---|---|---|
| `fct_inventory_daily` | day × warehouse × SKU (108,600 rows) | stock on hand, demand, days of supply, stockouts |
| `fct_orders` | order | fill rate, days to ship, on-time delivery |
| `fct_order_lines` | order line | revenue, lost revenue from stockouts, margin |
| `fct_purchase_order_lines` | PO line | supplier lead time, lateness, receipt fill rate |
| `dim_products`, `dim_warehouses`, `dim_suppliers`, `dim_date` | | |
| `rpt_reorder_recommendations` | warehouse × SKU, latest day | today's reorder list and suggested reorder points |
| `rpt_supplier_scorecard` | supplier | on time, in full, actual against quoted lead time |
| `rpt_weekly_kpis` | week × warehouse | the operations scorecard a dashboard reads |
| `rpt_weekly_kpis_by_channel` | week × warehouse × channel | fill rate and revenue for web, marketplace and wholesale |

## Data quality

`dbt build` runs **77 data tests and 1 unit test** alongside the models. If a test fails, the
models that depend on it are not built, so bad data does not reach the reports.

- **Generic tests:** unique and not-null keys, foreign keys between tables, allowed values.
- **Business rules:** stock never goes negative, a line never ships more than was ordered,
  nothing ships before it was ordered.
- **Reconciliation:** units that left the building in the stock ledger must match units shipped
  on the order lines. This flags 63 orders where the two systems disagree.
- **Source monitoring:** counts duplicate rows in the raw export (223 found) and warns if the
  data is more than a day old.
- **Unit test:** checks the order-line cleaning logic on hand-written input rows.

## Findings from the sample data

- Unit fill rate is about 96%. Stockouts cost about **$263,000** in lost revenue over 180 days.
- **64 SKU-warehouse pairs will run out before a new delivery can arrive**, even though purchase
  orders are already placed. The cause is reorder points that are too low for the supplier's
  lead time: 84 pairs have a reorder point below demand during lead time plus a 20% buffer.
  `rpt_reorder_recommendations` suggests a new reorder point for each.
- Supplier on-time rates range from 69% to 94%, and the least reliable supplier also has the
  longest lead time (14 days quoted).

## Run it locally

Needs Python 3.10 or newer. No accounts needed: the local target is a DuckDB file.

```bash
pip install -r requirements.txt
python data_generator/generate_data.py   # writes data/raw/*.csv
python scripts/load_raw.py               # loads them into warehouse.duckdb
cd dbt
dbt build                                # builds all models and runs all tests (~5 seconds)
dbt docs generate && dbt docs serve      # opens the lineage graph in your browser
```

## Run it on Snowflake

1. Start a free Snowflake trial.
2. Run `snowflake/setup.sql` in a Snowflake worksheet (replace `<your_user>` first).
   It creates an extra-small warehouse that suspends after 60 seconds, the database,
   schemas, a pipeline role and the stage.
3. Set your connection details. `SNOWFLAKE_USER` is your **login name**, which can differ from
   your user name: if you signed up with Google, it is usually your email. Check it with
   `describe user "<user name>";` and look at `LOGIN_NAME`.
   ```powershell
   # Windows PowerShell
   $env:SNOWFLAKE_ACCOUNT = "ORGNAME-ACCOUNTNAME"
   $env:SNOWFLAKE_USER = "your login name"
   $env:SNOWFLAKE_PASSWORD = Read-Host "Password"
   ```
   ```bash
   # macOS / Linux
   export SNOWFLAKE_ACCOUNT=ORGNAME-ACCOUNTNAME
   export SNOWFLAKE_USER="your login name"
   read -s -p "Password: " SNOWFLAKE_PASSWORD && export SNOWFLAKE_PASSWORD
   ```
   If you signed up with Google and have no password yet, set one in a worksheet:
   `use role accountadmin; alter user "<user name>" set password = '...';`
4. Load and build:
   ```bash
   python scripts/load_raw.py --target snowflake
   cd dbt && dbt build --target snowflake
   ```

## Run it on a schedule with Airflow

`airflow/dags/warehouse_inventory_pipeline.py` runs the steps every day at 06:00:
extract → load → freshness check → `dbt build` → docs. It retries each failed step twice.

```bash
pip install "apache-airflow>=3,<4"
export AIRFLOW__CORE__DAGS_FOLDER=$(pwd)/airflow/dags
airflow standalone                       # opens the Airflow UI at http://localhost:8080
```

Then, in the Airflow UI, set the Variable `inventory_project_dir` to the full path of this folder.

## Repository layout

```
data_generator/   generate_data.py: simulated warehouse exports
scripts/          load_raw.py: loads CSVs into DuckDB or Snowflake
snowflake/        setup.sql: one-time Snowflake setup
dbt/              models (staging, intermediate, marts), tests, macros
docs/images/      screenshots used in this README
airflow/dags/     the daily pipeline
.github/workflows/ rebuilds the live dbt docs site on every push to main
PLAN.md           build plan and interview notes
```
