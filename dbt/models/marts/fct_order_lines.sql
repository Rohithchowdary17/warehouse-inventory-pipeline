select
    l.order_line_id,
    l.order_id,
    o.order_date,
    o.warehouse_code,
    o.channel,
    l.sku,
    p.category,
    l.qty_ordered,
    l.qty_shipped,
    l.qty_ordered - l.qty_shipped                      as qty_short,
    l.unit_price,
    l.qty_shipped * l.unit_price                       as revenue,
    (l.qty_ordered - l.qty_shipped) * l.unit_price     as lost_revenue,
    l.qty_shipped * (l.unit_price - p.unit_cost)       as gross_margin,
    l.qty_shipped = l.qty_ordered                      as is_fully_filled
from {{ ref('stg_sales_order_lines') }} as l
inner join {{ ref('stg_sales_orders') }} as o on l.order_id = o.order_id
left join {{ ref('stg_products') }} as p on l.sku = p.sku
