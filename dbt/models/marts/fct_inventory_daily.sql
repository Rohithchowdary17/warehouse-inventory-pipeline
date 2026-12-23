-- One row per day, warehouse and SKU: what was on the shelf at the end of the day,
-- what moved, what customers wanted, and how many days the stock will last.
{% set lookback = var('demand_lookback_days') %}

with grid as (
    select d.date_day, w.warehouse_code, p.sku, p.unit_cost, p.is_active
    from {{ ref('dim_date') }} as d
    cross join {{ ref('stg_warehouses') }} as w
    cross join {{ ref('stg_products') }} as p
),

joined as (
    select
        g.date_day,
        g.warehouse_code,
        g.sku,
        g.unit_cost,
        g.is_active,
        coalesce(m.net_change, 0)      as net_change,
        coalesce(m.units_received, 0)  as units_received,
        coalesce(m.units_shipped, 0)   as units_shipped,
        coalesce(m.units_adjusted, 0)  as units_adjusted,
        coalesce(dm.units_demanded, 0) as units_demanded,
        coalesce(dm.units_short, 0)    as units_short
    from grid as g
    left join {{ ref('int_daily_movements') }} as m
        on g.date_day = m.date_day and g.warehouse_code = m.warehouse_code and g.sku = m.sku
    left join {{ ref('int_daily_demand') }} as dm
        on g.date_day = dm.date_day and g.warehouse_code = dm.warehouse_code and g.sku = dm.sku
),

running as (
    select
        *,
        sum(net_change) over (
            partition by warehouse_code, sku order by date_day
            rows between unbounded preceding and current row
        ) as on_hand_qty,
        avg(units_demanded * 1.0) over (
            partition by warehouse_code, sku order by date_day
            rows between {{ lookback - 1 }} preceding and current row
        ) as avg_daily_demand
    from joined
)

select
    date_day,
    warehouse_code,
    sku,
    warehouse_code || '|' || sku || '|' || cast(date_day as varchar) as inventory_day_id,
    is_active,
    on_hand_qty,
    on_hand_qty * unit_cost                                    as on_hand_value,
    units_received,
    units_shipped,
    units_adjusted,
    units_demanded,
    units_short,
    avg_daily_demand,
    case when avg_daily_demand > 0 then on_hand_qty / avg_daily_demand end as days_of_supply,
    on_hand_qty = 0 and is_active                              as is_stocked_out
from running
