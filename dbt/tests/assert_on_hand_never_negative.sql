-- Stock on hand can never go below zero. Any row returned is a ledger error.
select warehouse_code, sku, date_day, on_hand_qty
from {{ ref('fct_inventory_daily') }}
where on_hand_qty < 0
