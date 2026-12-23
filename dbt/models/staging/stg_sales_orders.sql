select
    trim(order_id)                    as order_id,
    trim(customer_id)                 as customer_id,
    trim(warehouse_code)              as warehouse_code,
    cast(order_ts as timestamp)       as ordered_at,
    cast(cast(order_ts as timestamp) as date) as order_date,
    lower(trim(channel))              as channel
from {{ source('raw', 'sales_orders') }}
