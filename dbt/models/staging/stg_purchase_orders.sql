select
    trim(po_id)                     as po_id,
    trim(supplier_id)               as supplier_id,
    trim(warehouse_code)            as warehouse_code,
    cast(order_date as date)        as order_date,
    cast(expected_date as date)     as expected_date
from {{ source('raw', 'purchase_orders') }}
