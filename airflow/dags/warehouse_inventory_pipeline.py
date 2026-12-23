"""
Daily warehouse inventory pipeline.

    extract  ->  load_raw  ->  check freshness  ->  dbt build (models + tests)  ->  report

Each step runs a script from this repository, so the pipeline behaves the same
in Airflow as it does when you run the commands by hand.

The DAG reads two Airflow Variables (Admin > Variables), with defaults:
    inventory_project_dir  where this repository lives      (/opt/airflow/project)
    inventory_target       duckdb or snowflake               (duckdb)
"""

from __future__ import annotations

from datetime import datetime, timedelta

from airflow.providers.standard.operators.bash import BashOperator
from airflow.sdk import Variable, dag

PROJECT_DIR = Variable.get("inventory_project_dir", default="/opt/airflow/project")
TARGET = Variable.get("inventory_target", default="duckdb")
DBT_TARGET = "snowflake" if TARGET == "snowflake" else "dev"
DBT = f"cd {PROJECT_DIR}/dbt && dbt"

default_args = {
    "owner": "data-engineering",
    "retries": 2,
    "retry_delay": timedelta(minutes=5),
}


@dag(
    dag_id="warehouse_inventory_pipeline",
    description="Load warehouse exports, build and test the inventory models in dbt.",
    schedule="0 6 * * *",                 # every day at 06:00, after the nightly export
    start_date=datetime(2026, 12, 1),
    catchup=False,
    max_active_runs=1,
    default_args=default_args,
    tags=["inventory", "dbt"],
)
def warehouse_inventory_pipeline():
    # In production this step would pull the nightly export from the warehouse
    # management system (an SFTP drop, an S3 bucket or an API). Here it regenerates
    # the sample data so the pipeline runs end to end.
    extract = BashOperator(
        task_id="extract_exports",
        bash_command=f"cd {PROJECT_DIR} && python data_generator/generate_data.py",
    )

    load_raw = BashOperator(
        task_id="load_raw",
        bash_command=f"cd {PROJECT_DIR} && python scripts/load_raw.py --target {TARGET}",
    )

    # Warns if the raw data is older than a day, fails if older than three (see _sources.yml).
    check_freshness = BashOperator(
        task_id="check_source_freshness",
        bash_command=f"{DBT} source freshness --target {DBT_TARGET}",
    )

    # Builds every model and runs its tests in dependency order.
    # A failing test stops the models downstream of it from being built.
    dbt_build = BashOperator(
        task_id="dbt_build",
        bash_command=f"{DBT} build --target {DBT_TARGET}",
    )

    # Writes the dbt docs site (lineage graph and column descriptions).
    dbt_docs = BashOperator(
        task_id="dbt_docs_generate",
        bash_command=f"{DBT} docs generate --target {DBT_TARGET}",
    )

    extract >> load_raw >> check_freshness >> dbt_build >> dbt_docs


warehouse_inventory_pipeline()
