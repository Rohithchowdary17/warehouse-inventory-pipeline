# Shortcuts. On Windows without make, run the commands after each target by hand.
.PHONY: setup data load build docs all clean

setup:
	pip install -r requirements.txt

data:
	python data_generator/generate_data.py

load:
	python scripts/load_raw.py

build:
	cd dbt && dbt build

docs:
	cd dbt && dbt docs generate && dbt docs serve

all: data load build

clean:
	rm -rf data/raw warehouse.duckdb dbt/target dbt/logs
