-- Net change to stock per warehouse, SKU and day, split by movement type.
select
    movement_date                                                      as date_day,
    warehouse_code,
    sku,
    sum(quantity)                                                      as net_change,
    sum(case when movement_type = 'receipt'    then quantity  else 0 end) as units_received,
    sum(case when movement_type = 'shipment'   then -quantity else 0 end) as units_shipped,
    sum(case when movement_type = 'adjustment' then quantity  else 0 end) as units_adjusted
from {{ ref('stg_inventory_movements') }}
group by 1, 2, 3
