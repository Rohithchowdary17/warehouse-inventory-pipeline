select
    p.sku,
    p.product_name,
    p.category,
    p.supplier_id,
    s.supplier_name,
    s.quoted_lead_time_days,
    p.unit_cost,
    p.unit_price,
    p.unit_price - p.unit_cost                          as unit_margin,
    (p.unit_price - p.unit_cost) / nullif(p.unit_price, 0) as margin_pct,
    p.reorder_point,
    p.order_up_to_level,
    p.is_active
from {{ ref('stg_products') }} as p
left join {{ ref('stg_suppliers') }} as s
    on p.supplier_id = s.supplier_id
