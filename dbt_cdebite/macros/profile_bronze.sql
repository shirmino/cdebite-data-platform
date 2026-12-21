{% macro profile_bronze(schema_name='bronze') %}
    {% set tables_query %}
        select table_name
        from information_schema.tables
        where table_catalog = 'cdebite'
          and table_schema = '{{ schema_name }}'
        order by table_name
    {% endset %}

    {% set tables = run_query(tables_query).columns[0].values() %}

    {% for table in tables %}
        {% set cols_query %}
            select column_name, data_type
            from information_schema.columns
            where table_catalog = 'cdebite'
              and table_schema = '{{ schema_name }}'
              and table_name = '{{ table }}'
            order by ordinal_position
        {% endset %}

        {% set cols = run_query(cols_query) %}
        {% do log("\n=== " ~ table ~ " ===", info=True) %}

        {% for row in cols %}
            {% set col_name = row[0] %}
            {% set data_type = row[1] %}
            {% set check_query %}
                select
                    count(*) as total_rows,
                    sum(case when `{{ col_name }}` is null then 1 else 0 end) as null_cnt
                    {% if data_type == 'STRING' %}
                    , sum(case when lower(trim(`{{ col_name }}`)) in ('null', '-', '', 'n/a') then 1 else 0 end) as placeholder_cnt
                    , count(distinct `{{ col_name }}`) - count(distinct lower(trim(`{{ col_name }}`))) as case_drift_cnt
                    {% endif %}
                from `cdebite`.`{{ schema_name }}`.`{{ table }}`
            {% endset %}

            {% set stats = run_query(check_query).rows[0] %}
            {% set null_cnt = stats[1] %}
            {% set placeholder_cnt = stats[2] if data_type == 'STRING' else 0 %}
            {% set case_drift_cnt = stats[3] if data_type == 'STRING' else 0 %}

            {% if null_cnt > 0 or placeholder_cnt > 0 or case_drift_cnt > 0 %}
                {% do log(
                    "  " ~ col_name ~ " (" ~ data_type ~ ") -> nulls=" ~ null_cnt
                    ~ ", placeholders=" ~ placeholder_cnt
                    ~ ", case_drift=" ~ case_drift_cnt,
                    info=True
                ) %}
            {% endif %}
        {% endfor %}
    {% endfor %}
{% endmacro %}