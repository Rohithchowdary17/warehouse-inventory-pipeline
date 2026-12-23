select
    trim(receipt_id)                        as receipt_id,
    trim(po_id)                             as po_id,
    trim(po_id) || '-' || upper(trim(sku))  as po_line_id,
    upper(trim(sku))                        as sku,
    cast(received_date as date)             as received_date,
    cast(qty_received as integer)           as qty_received
from {{ source('raw', 'po_receipts') }}
