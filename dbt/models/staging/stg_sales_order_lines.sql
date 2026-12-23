-- Cleans the order-line export:
--   1. standardizes SKU codes (the export sometimes has spaces and lower case)
--   2. drops rows with a quantity of 0, which are not real lines
--   3. removes exact duplicate rows that come from re-sent exports
with source as (
    select
        trim(order_id)                     as order_id,
        cast(line_number as integer)       as line_number,
        upper(trim(sku))                   as sku,
        cast(qty_ordered as integer)       as qty_ordered,
        cast(qty_shipped as integer)       as qty_shipped,
        cast(unit_price as decimal(12, 2)) as unit_price,
        _loaded_at
    from {{ source('raw', 'sales_order_lines') }}
),

deduplicated as (
    select *
    from source
    where qty_ordered > 0
    qualify row_number() over (partition by order_id, line_number order by _loaded_at desc) = 1
)

select
    order_id || '-' || cast(line_number as varchar) as order_line_id,
    order_id,
    line_number,
    sku,
    qty_ordered,
    qty_shipped,
    unit_price
from deduplicated
