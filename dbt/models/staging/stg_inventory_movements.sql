select
    trim(movement_id)                       as movement_id,
    cast(movement_date as date)             as movement_date,
    trim(warehouse_code)                    as warehouse_code,
    upper(trim(sku))                        as sku,
    cast(quantity as integer)               as quantity,
    lower(trim(movement_type))              as movement_type,
    trim(reference_id)                      as reference_id,
    nullif(trim(reason), '')                as reason
from {{ source('raw', 'inventory_movements') }}
