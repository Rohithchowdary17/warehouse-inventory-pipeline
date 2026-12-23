-- Weekly scorecard per warehouse and sales channel.
select
    cast({{ dbt.date_trunc('week', 'order_date') }} as date) as week_start,
    warehouse_code,
    channel,
    count(*)                                                  as orders,
    sum(revenue)                                              as revenue,
    sum(lost_revenue)                                         as lost_revenue,
    sum(units_shipped) * 1.0 / nullif(sum(units_ordered), 0)  as unit_fill_rate,
    avg(case when is_fully_filled then 1.0 else 0.0 end)      as order_fill_rate
from {{ ref('fct_orders') }}
group by 1, 2, 3