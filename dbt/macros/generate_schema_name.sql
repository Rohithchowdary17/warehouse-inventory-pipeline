{#
  By default dbt names custom schemas "<target schema>_<custom schema>", such as main_staging.
  This project wants plain names (staging, marts) on every target, so use the custom name as is.
#}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {{ target.schema }}
    {%- else -%}
        {{ custom_schema_name | trim }}
    {%- endif -%}
{%- endmacro %}
