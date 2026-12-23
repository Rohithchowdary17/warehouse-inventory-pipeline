"""
Load the CSV files in data/raw/ into the RAW layer of the warehouse.

Two targets:
  duckdb     (default) a local file, warehouse.duckdb. No account needed.
  snowflake  your Snowflake account. Uploads the files to an internal stage
             with PUT, then runs COPY INTO. Run snowflake/setup.sql once first.

Every raw table keeps all columns as text, plus two audit columns
(_source_file, _loaded_at). Types are applied later, in the dbt staging
models. This mirrors how most teams land data: load exactly what arrived,
then clean it in a layer you can test and rebuild.

Each run fully replaces the raw tables, so it is safe to run again.

Usage:
    python scripts/load_raw.py                    # DuckDB
    python scripts/load_raw.py --target snowflake # Snowflake (needs env vars, see README)
"""

from __future__ import annotations

import argparse
import csv
import os
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RAW_DIR = ROOT / "data" / "raw"
DUCKDB_PATH = ROOT / "warehouse.duckdb"

TABLES = [
    "warehouses", "suppliers", "products",
    "sales_orders", "sales_order_lines", "shipments",
    "purchase_orders", "purchase_order_lines", "po_receipts",
    "inventory_movements",
]


def header_of(table: str) -> list[str]:
    with (RAW_DIR / f"{table}.csv").open(encoding="utf-8") as f:
        return next(csv.reader(f))


def load_duckdb() -> None:
    import duckdb

    con = duckdb.connect(str(DUCKDB_PATH))
    con.execute("create schema if not exists raw")
    for t in TABLES:
        path = (RAW_DIR / f"{t}.csv").as_posix()
        con.execute(f"""
            create or replace table raw.{t} as
            select *, '{t}.csv' as _source_file, current_timestamp as _loaded_at
            from read_csv('{path}', header = true, all_varchar = true)
        """)
        n = con.execute(f"select count(*) from raw.{t}").fetchone()[0]
        print(f"  raw.{t:<22} {n:>7,} rows")
    con.close()
    print(f"Loaded into {DUCKDB_PATH.name}")


def load_snowflake() -> None:
    import snowflake.connector  # pip install snowflake-connector-python

    con = snowflake.connector.connect(
        account=os.environ["SNOWFLAKE_ACCOUNT"],
        user=os.environ["SNOWFLAKE_USER"],
        password=os.environ["SNOWFLAKE_PASSWORD"],
        role=os.environ.get("SNOWFLAKE_ROLE", "TRANSFORMER"),
        warehouse=os.environ.get("SNOWFLAKE_WAREHOUSE", "INVENTORY_WH"),
        database=os.environ.get("SNOWFLAKE_DATABASE", "INVENTORY"),
        schema="RAW",
    )
    cur = con.cursor()
    try:
        for t in TABLES:
            cols = ", ".join(f'"{c.upper()}" varchar' for c in header_of(t))
            cur.execute(f"create or replace table raw.{t} ({cols}, _source_file varchar, "
                        f"_loaded_at timestamp_ntz default current_timestamp())")
            cur.execute(f"put file://{(RAW_DIR / f'{t}.csv').as_posix()} @raw.landing/{t}/ "
                        f"auto_compress = true overwrite = true")
            n_cols = len(header_of(t))
            select_cols = ", ".join(f"${i}" for i in range(1, n_cols + 1))
            cur.execute(f"""
                copy into raw.{t}
                from (select {select_cols}, metadata$filename, current_timestamp()
                      from @raw.landing/{t}/)
                file_format = (format_name = 'raw.csv_format')
                on_error = 'abort_statement'
            """)
            cur.execute(f"select count(*) from raw.{t}")
            print(f"  RAW.{t.upper():<22} {cur.fetchone()[0]:>7,} rows")
    finally:
        cur.close()
        con.close()


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--target", choices=["duckdb", "snowflake"], default="duckdb")
    args = parser.parse_args()

    missing = [t for t in TABLES if not (RAW_DIR / f"{t}.csv").exists()]
    if missing:
        raise SystemExit(f"Missing CSVs: {missing}. Run data_generator/generate_data.py first.")

    print(f"Loading raw tables into {args.target}...")
    load_duckdb() if args.target == "duckdb" else load_snowflake()


if __name__ == "__main__":
    main()
