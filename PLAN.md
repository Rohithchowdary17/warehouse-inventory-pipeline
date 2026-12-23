# Build plan: Warehouse Inventory Pipeline

The starter code already runs end to end on your laptop. The plan below is about making it
**yours**: understanding every piece well enough to defend it in an interview, moving it to
Snowflake, scheduling it, and adding the parts that show real data engineering judgment.

Budget: about 8–10 hours a week for 4 weeks.

---

## Week 1 — Run it, read it, own it

**Goal:** explain every layer without looking at the code.

- [ ] Create a GitHub repo `warehouse-inventory-pipeline` and push this folder.
- [ ] Run it locally (README, "Run it locally"). Confirm `PASS=98 WARN=2`.
- [ ] Open the lineage graph: `cd dbt && dbt docs generate && dbt docs serve`.
- [ ] Read the models in this order, and write one sentence on what each one does:
  1. `staging/stg_sales_order_lines.sql` (cleaning and dedup)
  2. `intermediate/int_daily_movements.sql` and `int_daily_demand.sql`
  3. `marts/fct_inventory_daily.sql` (running totals with window functions)
  4. `marts/rpt_reorder_recommendations.sql`
- [ ] Break something on purpose: in `stg_sales_order_lines.sql`, remove the `qualify` line and
      run `dbt build`. Watch the uniqueness test fail and the downstream models get skipped.
      Put it back.
- [ ] **Add one thing yourself:** a `channel` breakdown to `rpt_weekly_kpis`
      (web vs marketplace vs wholesale fill rate). Add a test for it.

**You can now say:** "Raw keeps the data exactly as it arrived, staging cleans it once,
marts answer business questions. Every layer is tested."

## Week 2 — Move it to Snowflake

**Goal:** the same project running on a real cloud warehouse.

- [x] Start a Snowflake trial and run `snowflake/setup.sql`.
- [x] `python scripts/load_raw.py --target snowflake`, then `dbt build --target snowflake`.
      Fix anything that differs between DuckDB and Snowflake (note it down: good interview story).
- [ ] **Make `fct_order_lines` incremental** so each run only processes new orders
      (`materialized='incremental'`, `unique_key='order_line_id'`, `is_incremental()` filter).
      Compare run times before and after in Snowflake's Query History.
- [ ] Add a **dbt snapshot** on `stg_products` so price and cost changes are kept as history
      (slowly changing dimension, type 2).
- [ ] Check the cost: Admin › Cost Management. Note how auto-suspend keeps it near zero.

**You can now say:** "I used incremental models to avoid reprocessing history, and snapshots
to track price changes over time."

## Week 3 — Schedule it with Airflow

**Goal:** the pipeline runs itself and tells you when it breaks.

- [ ] Run Airflow locally (README, "Run it on a schedule with Airflow") and trigger the DAG.
- [ ] Change the generator to produce **one new day per run** instead of the full history
      (keep the state in a small file), so each daily run adds new data like a real export.
- [ ] Make the load step incremental too: append new files instead of replacing tables,
      and use `_source_file` to avoid loading the same file twice.
- [ ] Add failure alerts: an `on_failure_callback` that sends an email or Slack message.
- [ ] Optional: run Airflow in Docker with `docker compose` (official Airflow compose file).

**You can now say:** "The pipeline is idempotent: re-running a day doesn't duplicate data."

## Week 4 — Show it

**Goal:** something a recruiter can see in 30 seconds.

- [ ] Build a dashboard on `rpt_weekly_kpis` and `rpt_reorder_recommendations`
      (Power BI, or Streamlit if you want it online for free). Three views: weekly scorecard,
      today's reorder list, supplier scorecard.
- [ ] Add screenshots of the dashboard and the dbt lineage graph to the README.
- [ ] Record a 2-minute walkthrough video (Loom or similar).
- [ ] Update the README findings with your own numbers.
- [ ] Add the project to LinkedIn (entry below) and write a short post about one problem
      you solved.

---

## Interview questions you should be ready for

**Why load raw data as text?**
If a file has a bad value, a typed load fails and you lose the whole file. Loading as text
never fails, and staging decides what to do with bad values, in code that is tested and versioned.

**Why is demand based on orders, not shipments?**
During a stockout nothing ships, but customers still wanted the product. Using shipments would
make demand look lowest exactly when stock is most needed, and reorder points would drop.

**What happens when a test fails?**
`dbt build` runs models and tests in dependency order. If a test on a staging model fails, every
model downstream of it is skipped, so the reports keep yesterday's correct numbers instead of
today's wrong ones.

**What did your data quality checks find?**
223 duplicate rows in the order-line export, and 63 orders where the stock ledger and the order
lines disagree on units shipped. The second one is set to warn, not fail, because it needs
investigation with the warehouse team rather than stopping the pipeline.

**What did the data tell the business?**
Stockouts cost about $263K in lost revenue over 180 days. 64 SKU-warehouse pairs would run out
before a delivery could arrive even with purchase orders already placed, because their reorder
points were set below demand during the supplier's lead time. The reorder report suggests new
reorder points.

**What would you change for production?**
Incremental loads instead of full refresh, alerting, CI that runs `dbt build` on every pull
request, secrets in a vault instead of environment variables, and a real extract from the
warehouse system's API or file drop.

**What are the simplifications?**
Unfilled order lines are treated as lost sales, not backorders. One shipment per order.
Sample data is simulated. Say this openly; it shows you know the difference.

---

## Resume bullets (update the numbers once you've run it on Snowflake)

- Built an end-to-end inventory pipeline (Python, Snowflake, dbt, Airflow) modeling 125K+
  warehouse records across 3 fulfillment centers into fact, dimension and reporting tables.
- Implemented 78 automated data quality tests, including ledger-to-order reconciliation, that
  caught 223 duplicate export rows and 63 cross-system mismatches before they reached reports.
- Designed a reorder recommendation model that identified 64 SKU-warehouse pairs at risk of
  stockout and suggested corrected reorder points, against $263K in modeled lost revenue.

## LinkedIn entry

**Warehouse Inventory Pipeline (Snowflake + dbt + Airflow)**

Flags which products will run out before a new delivery can arrive, and suggests corrected
reorder points. I built the full pipeline: Python loaders into Snowflake, dbt models with 78
automated data quality tests, and a daily Airflow schedule. On 180 days of simulated data from
three warehouses, it found 64 product-warehouse pairs at stockout risk and $263K in lost revenue.

**Skills:** Snowflake, dbt, Apache Airflow, SQL, Python, Data Modeling, Data Quality
