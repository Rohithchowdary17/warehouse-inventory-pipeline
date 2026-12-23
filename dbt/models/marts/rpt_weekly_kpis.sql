-- The weekly operations scorecard per warehouse. This is the table a dashboard reads.
with orders as (
    select
        cast({{ dbt.date_trunc('week', 'order_date') }} as date) as week_start,
        warehouse_code,
        count(*)                                                     as orders,
        sum(revenue)                                                 as revenue,
        sum(lost_revenue)                                            as lost_revenue,
        sum(units_shipped) * 1.0 / nullif(sum(units_ordered), 0)     as unit_fill_rate,
        avg(case when is_fully_filled then 1.0 else 0.0 end)         as order_fill_rate,
        avg(case when is_shipped then
                case when days_to_ship <= 1 then 1.0 else 0.0 end end) as shipped_within_1_day_rate,
        avg(case when is_delivered_on_time then 1.0
                 when is_delivered_on_time is not null then 0.0 end) as on_time_delivery_rate
    from {{ ref('fct_orders') }}
    group by 1, 2
),

inventory as (
    select
        d.week_start,
        i.warehouse_code,
        sum(i.on_hand_value) / count(distinct i.date_day)            as avg_inventory_value,
        avg(case when i.is_active then
                case when i.is_stocked_out then 1.0 else 0.0 end end) as stockout_rate
    from {{ ref('fct_inventory_daily') }} as i
    inner join {{ ref('dim_date') }} as d on i.date_day = d.date_day
    group by 1, 2
)

select
    o.week_start,
    o.warehouse_code,
    o.orders,
    o.revenue,
    o.lost_revenue,
    o.unit_fill_rate,
    o.order_fill_rate,
    o.shipped_within_1_day_rate,
    o.on_time_delivery_rate,
    i.avg_inventory_value,
    i.stockout_rate
from orders as o
left join inventory as i
    on o.week_start = i.week_start and o.warehouse_code = i.warehouse_code
