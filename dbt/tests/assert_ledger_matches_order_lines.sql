-- Reconciliation: units the stock ledger says left the building for each order
-- should equal the units shipped on that order's lines.
-- Set to warn: it flags real mismatches between the two systems for investigation
-- without stopping the pipeline.
{{ config(severity = 'warn') }}

with ledger as (
    select reference_id as order_id, -sum(quantity) as units_shipped_ledger
    from {{ ref('stg_inventory_movements') }}
    where movement_type = 'shipment'
    group by 1
),

lines as (
    select order_id, sum(qty_shipped) as units_shipped_lines
    from {{ ref('stg_sales_order_lines') }}
    group by 1
)

select
    coalesce(ledger.order_id, lines.order_id) as order_id,
    coalesce(units_shipped_ledger, 0)         as units_shipped_ledger,
    coalesce(units_shipped_lines, 0)          as units_shipped_lines
from ledger
full outer join lines on ledger.order_id = lines.order_id
where coalesce(units_shipped_ledger, 0) <> coalesce(units_shipped_lines, 0)
