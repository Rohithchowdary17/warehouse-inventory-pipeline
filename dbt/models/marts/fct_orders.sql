-- One row per customer order, with fulfillment and delivery performance.
with lines as (
    select
        order_id,
        count(*)            as line_count,
        sum(qty_ordered)    as units_ordered,
        sum(qty_shipped)    as units_shipped,
        sum(revenue)        as revenue,
        sum(lost_revenue)   as lost_revenue,
        min(case when is_fully_filled then 1 else 0 end) = 1 as is_fully_filled
    from {{ ref('fct_order_lines') }}
    group by 1
)

select
    o.order_id,
    o.customer_id,
    o.warehouse_code,
    o.channel,
    o.ordered_at,
    o.order_date,
    coalesce(l.line_count, 0)       as line_count,
    coalesce(l.units_ordered, 0)    as units_ordered,
    coalesce(l.units_shipped, 0)    as units_shipped,
    coalesce(l.revenue, 0)          as revenue,
    coalesce(l.lost_revenue, 0)     as lost_revenue,
    coalesce(l.is_fully_filled, false) as is_fully_filled,
    s.shipment_id,
    s.carrier,
    s.ship_date,
    s.promised_date,
    s.delivered_date,
    s.shipment_id is not null                                    as is_shipped,
    {{ dbt.datediff('o.order_date', 's.ship_date', 'day') }}       as days_to_ship,
    {{ dbt.datediff('s.ship_date', 's.delivered_date', 'day') }}   as transit_days,
    case
        when s.delivered_date is null then null
        else s.delivered_date <= s.promised_date
    end                                                          as is_delivered_on_time
from {{ ref('stg_sales_orders') }} as o
left join lines as l on o.order_id = l.order_id
left join {{ ref('stg_shipments') }} as s on o.order_id = s.order_id
