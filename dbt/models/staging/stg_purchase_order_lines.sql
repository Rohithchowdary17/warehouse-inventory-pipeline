select
    trim(po_id) || '-' || upper(trim(sku))  as po_line_id,
    trim(po_id)                             as po_id,
    cast(line_number as integer)            as line_number,
    upper(trim(sku))                        as sku,
    cast(qty_ordered as integer)            as qty_ordered,
    cast(unit_cost as decimal(12, 2))       as unit_cost
from {{ source('raw', 'purchase_order_lines') }}
