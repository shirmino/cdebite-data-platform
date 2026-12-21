{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('telemetry', 'app_events') }}
),

renamed as (
    select
        -- Primary & foreign keys
        cast(event_id as string)                                    as event_id,
        cast(session_id as string)                                  as session_id,
        cast(user_id as string)                                     as user_id,
        cast(order_id as string)                                    as order_id,
        cast(restaurant_id as string)                               as restaurant_id,

        -- Event attributes
        lower(trim(event_name))                                     as event_name,
        upper(trim(promo_code))                                     as promo_code,
        lower(trim(device_platform))                                as device_platform,
        trim(app_version)                                           as app_version,
        trim(city)                                                  as city,
        event_properties,

        -- Timestamps
        event_timestamp                                             as event_ts,
        ingested_at,

        -- Lineage & partition metadata
        _ingested_at,
        _source_key,
        year,
        month,
        day,
        current_timestamp()                                         as _dbt_loaded_at
    from source
    where event_id is not null
),

deduplicated as (
    select *
    from renamed
    qualify row_number() over (
        partition by event_id
        order by event_ts desc nulls last
    ) = 1
)

select * from deduplicated