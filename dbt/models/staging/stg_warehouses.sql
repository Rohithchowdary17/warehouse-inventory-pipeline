select
    trim(warehouse_code)  as warehouse_code,
    trim(warehouse_name)  as warehouse_name,
    trim(city)            as city,
    upper(trim(state))    as state
from {{ source('raw', 'warehouses') }}
