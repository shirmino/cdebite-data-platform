{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('gsheets', 'marketing_campaigns_promos') }}
),

renamed as (
    select
        -- Primary key
        trim(campaign_promo_id)                                     as campaign_promo_id,

        -- Campaign attributes
        trim(campaign_name)                                         as campaign_name,
        upper(trim(promo_code))                                     as promo_code,
        lower(trim(discount_type))                                  as discount_type,
        cast(discount_value as decimal(10, 2))                      as discount_value,
        cast(min_order_subtotal as decimal(10, 2))                  as min_order_subtotal,
        trim(target_city)                                           as target_city,

        -- Dates
        to_date(start_date)                                         as start_date,
        to_date(end_date)                                           as end_date,

        -- Lineage metadata
        _ingested_at,
        _source_sheet,
        ingest_date,
        current_timestamp()                                         as _dbt_loaded_at
    from source
    where campaign_promo_id is not null
),

deduplicated as (
    select *
    from renamed
    qualify row_number() over (
        partition by campaign_promo_id
        order by start_date desc nulls last
    ) = 1
)

select * from deduplicated