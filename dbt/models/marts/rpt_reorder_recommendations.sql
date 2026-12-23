-- What to reorder today: for every active SKU in every warehouse, the latest stock
-- position, open purchase orders, how long stock will last, and a suggested quantity.
with latest as (
    select *
    from {{ ref('fct_inventory_daily') }}
    where date_day = (select max(date_day) from {{ ref('fct_inventory_daily') }})
      and is_active
),

open_po as (
    select warehouse_code, sku, sum(qty_ordered) as qty_on_order
    from {{ ref('fct_purchase_order_lines') }}
    where status = 'open'
    group by 1, 2
),

position as (
    select
        l.date_day                                   as as_of_date,
        l.warehouse_code,
        l.sku,
        p.product_name,
        p.category,
        p.supplier_name,
        p.quoted_lead_time_days,
        p.reorder_point,
        p.order_up_to_level,
        p.unit_cost,
        l.on_hand_qty,
        coalesce(o.qty_on_order, 0)                  as qty_on_order,
        l.on_hand_qty + coalesce(o.qty_on_order, 0)  as inventory_position,
        l.avg_daily_demand,
        l.days_of_supply
    from latest as l
    inner join {{ ref('dim_products') }} as p on l.sku = p.sku
    left join open_po as o on l.warehouse_code = o.warehouse_code and l.sku = o.sku
)

select
    *,
    inventory_position <= reorder_point                                  as needs_reorder,
    case
        when inventory_position <= reorder_point then order_up_to_level - inventory_position
        else 0
    end                                                                  as recommended_order_qty,
    case
        when inventory_position <= reorder_point
            then (order_up_to_level - inventory_position) * unit_cost
        else 0
    end                                                                  as recommended_order_value,
    -- Stock runs out before a new order could arrive.
    coalesce(days_of_supply < quoted_lead_time_days, false)              as is_stockout_risk,
    -- Enough stock to cover demand during the supplier's lead time, plus a safety buffer.
    cast(ceil(avg_daily_demand * quoted_lead_time_days * {{ var('safety_stock_factor') }}) as integer)
                                                                         as suggested_reorder_point,
    reorder_point < ceil(avg_daily_demand * quoted_lead_time_days * {{ var('safety_stock_factor') }})
                                                                         as is_reorder_point_too_low
from position
