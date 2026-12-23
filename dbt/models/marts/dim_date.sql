-- One row per calendar day covered by the stock ledger.
with recursive spine (date_day) as (
    select min(movement_date) from {{ ref('stg_inventory_movements') }}
    union all
    select cast({{ dbt.dateadd('day', 1, 'date_day') }} as date)
    from spine
    where date_day < (select max(movement_date) from {{ ref('stg_inventory_movements') }})
)

select
    date_day,
    cast({{ dbt.date_trunc('week', 'date_day') }} as date)  as week_start,
    cast({{ dbt.date_trunc('month', 'date_day') }} as date) as month_start,
    extract(year from date_day)                            as year,
    extract(month from date_day)                           as month,
    extract(day from date_day)                             as day_of_month
from spine
