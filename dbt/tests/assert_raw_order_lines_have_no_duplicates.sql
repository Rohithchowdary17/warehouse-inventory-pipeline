-- Monitors the source export. Duplicates are expected and removed in staging,
-- so this warns instead of failing: it shows how often the export repeats rows.
{{ config(severity = 'warn') }}

select order_id, line_number, count(*) as copies
from {{ source('raw', 'sales_order_lines') }}
group by 1, 2
having count(*) > 1
