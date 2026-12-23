-- One row per SKU on a purchase order: did the supplier deliver on time and in full?
select
    pl.po_line_id,
    pl.po_id,
    po.supplier_id,
    po.warehouse_code,
    pl.sku,
    po.order_date,
    po.expected_date,
    r.received_date,
    pl.qty_ordered,
    coalesce(r.qty_received, 0)                                     as qty_received,
    pl.qty_ordered * pl.unit_cost                                   as order_value,
    coalesce(r.qty_received, 0) * 1.0 / nullif(pl.qty_ordered, 0)   as receipt_fill_rate,
    {{ dbt.datediff('po.order_date', 'r.received_date', 'day') }}    as actual_lead_time_days,
    {{ dbt.datediff('po.expected_date', 'r.received_date', 'day') }} as days_late,
    case when r.received_date is null then 'open' else 'received' end as status,
    case
        when r.received_date is null then null
        else r.received_date <= po.expected_date
    end                                                             as is_on_time
from {{ ref('stg_purchase_order_lines') }} as pl
inner join {{ ref('stg_purchase_orders') }} as po on pl.po_id = po.po_id
left join {{ ref('stg_po_receipts') }} as r on pl.po_line_id = r.po_line_id
