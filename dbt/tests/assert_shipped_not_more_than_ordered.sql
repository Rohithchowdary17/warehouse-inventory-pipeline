-- A line cannot ship more units than the customer ordered.
select order_line_id, qty_ordered, qty_shipped
from {{ ref('stg_sales_order_lines') }}
where qty_shipped > qty_ordered or qty_shipped < 0
