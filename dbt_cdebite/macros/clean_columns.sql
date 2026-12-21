{% macro clean_string(col) %}
    nullif(nullif(nullif(trim(cast({{ col }} as string)), ''), 'null'), '-')
{% endmacro %}

{% macro clean_upper(col) %}
    upper({{ clean_string(col) }})
{% endmacro %}