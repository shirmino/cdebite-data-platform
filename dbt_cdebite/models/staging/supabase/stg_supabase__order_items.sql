{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('supabase', 'order_items') }}
),

renamed as (
    select
        -- Primary & foreign keys
        cast(order_item_id as string)                               as order_item_id,
        cast(order_id as string)                                    as order_id,

        -- Item details
        trim(item_name)                                             as item_name,
        lower(trim(item_category))                                  as item_category,
        cast(quantity as int)                                       as quantity,

        -- Financials
        cast(unit_price as decimal(10, 2))                          as unit_price,
        cast(coalesce(line_total, quantity * unit_price) as decimal(10, 2)) as line_total,

        -- Timestamps
        created_at,

        -- Lineage metadata
        _ingested_at,
        _source_table,
        ingest_date,
        current_timestamp()                                         as _dbt_loaded_at
    from source
    where order_item_id is not null
),

deduplicated as (
    select *
    from renamed
    qualify row_number() over (
        partition by order_item_id
        order by created_at desc nulls last
    ) = 1
)

select * from deduplicated