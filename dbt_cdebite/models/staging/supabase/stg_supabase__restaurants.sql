{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('supabase', 'restaurants') }}
),

renamed as (
    select
        -- Primary key
        cast(restaurant_id as string)                               as restaurant_id,

        -- Attributes
        trim(restaurant_name)                                       as restaurant_name,
        lower(trim(cuisine_type))                                   as cuisine_type,
        trim(city)                                                  as city,
        trim(street_address)                                        as street_address,
        cast(latitude as decimal(9, 6))                             as latitude,
        cast(longitude as decimal(9, 6))                            as longitude,
        cast(avg_prep_time_mins as int)                             as avg_prep_time_mins,
        cast(is_active as boolean)                                  as is_active,

        -- Timestamps
        created_at,
        updated_at,

        -- Lineage metadata
        _ingested_at,
        _source_table,
        ingest_date,
        current_timestamp()                                         as _dbt_loaded_at
    from source
    where restaurant_id is not null
),

deduplicated as (
    select *
    from renamed
    qualify row_number() over (
        partition by restaurant_id
        order by updated_at desc nulls last, created_at desc nulls last
    ) = 1
)

select * from deduplicated