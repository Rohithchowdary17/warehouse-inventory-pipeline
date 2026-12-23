-- Units customers asked for, per warehouse, SKU and day.
-- Demand comes from orders, not shipments: during a stockout nothing ships,
-- but customers still wanted the product.
select
    o.order_date                     as date_day,
    o.warehouse_code,
    l.sku,
    sum(l.qty_ordered)               as units_demanded,
    sum(l.qty_ordered - l.qty_shipped) as units_short
from {{ ref('stg_sales_order_lines') }} as l
inner join {{ ref('stg_sales_orders') }} as o
    on l.order_id = o.order_id
group by 1, 2, 3
