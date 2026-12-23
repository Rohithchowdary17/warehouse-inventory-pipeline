select
    upper(trim(sku))                      as sku,
    trim(product_name)                    as product_name,
    trim(category)                        as category,
    trim(supplier_id)                     as supplier_id,
    cast(unit_cost as decimal(12, 2))     as unit_cost,
    cast(unit_price as decimal(12, 2))    as unit_price,
    cast(reorder_point as integer)        as reorder_point,
    cast(order_up_to_level as integer)    as order_up_to_level,
    cast(is_active as boolean)            as is_active
from {{ source('raw', 'products') }}
