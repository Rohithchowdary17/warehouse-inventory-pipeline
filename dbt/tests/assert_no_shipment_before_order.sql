-- An order cannot ship before it was placed.
select order_id, order_date, ship_date
from {{ ref('fct_orders') }}
where ship_date < order_date
