{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('telemetry', 'driver_gps_pings') }}
),

renamed as (
    select
        -- Primary & foreign keys
        cast(ping_id as string)                                     as ping_id,
        cast(courier_id as string)                                  as courier_id,
        cast(order_id as string)                                    as order_id,

        -- Geospatial & telemetry
        cast(latitude as decimal(9, 6))                             as latitude,
        cast(longitude as decimal(9, 6))                            as longitude,
        cast(speed_kmh as decimal(6, 2))                            as speed_kmh,
        cast(heading_deg as decimal(5, 2))                          as heading_deg,
        cast(accuracy_m as decimal(8, 2))                           as accuracy_m,
        lower(trim(courier_status))                                 as courier_status,
        cast(battery_pct as int)                                    as battery_pct,

        -- Timestamps
        ping_timestamp                                              as ping_ts,
        received_at,

        -- Lineage & partition metadata
        _ingested_at,
        _source_key,
        year,
        month,
        day,
        current_timestamp()                                         as _dbt_loaded_at
    from source
    where ping_id is not null
),

deduplicated as (
    select *
    from renamed
    qualify row_number() over (
        partition by ping_id
        order by ping_ts desc nulls last
    ) = 1
)

select * from deduplicated