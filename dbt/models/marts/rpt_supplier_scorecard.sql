-- How reliable each supplier is: on time, in full, and how their real lead time
-- compares with the one they quote.
select
    s.supplier_id,
    s.supplier_name,
    s.country,
    s.quoted_lead_time_days,
    count(*)                                                            as po_lines,
    sum(case when f.status = 'received' then 1 else 0 end)              as po_lines_received,
    avg(case when f.is_on_time then 1.0 when f.is_on_time is not null then 0.0 end) as on_time_rate,
    sum(f.qty_received) * 1.0 / nullif(sum(case when f.status = 'received' then f.qty_ordered end), 0)
                                                                        as receipt_fill_rate,
    avg(f.actual_lead_time_days * 1.0)                                  as avg_actual_lead_time_days,
    avg(case when f.days_late > 0 then f.days_late * 1.0 end)           as avg_days_late_when_late,
    sum(f.order_value)                                                  as total_order_value
from {{ ref('fct_purchase_order_lines') }} as f
inner join {{ ref('dim_suppliers') }} as s on f.supplier_id = s.supplier_id
group by 1, 2, 3, 4
