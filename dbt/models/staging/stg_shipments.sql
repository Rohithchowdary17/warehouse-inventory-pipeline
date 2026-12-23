select
    trim(shipment_id)                                as shipment_id,
    trim(order_id)                                   as order_id,
    coalesce(nullif(trim(carrier), ''), 'UNKNOWN')   as carrier,
    cast(ship_date as date)                          as ship_date,
    cast(promised_date as date)                      as promised_date,
    cast(nullif(trim(delivered_date), '') as date)   as delivered_date
from {{ source('raw', 'shipments') }}
