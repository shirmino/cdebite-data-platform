{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('gsheets', 'courier_shifts_incentives') }}
),

renamed as (
    select
        -- Primary & foreign keys
        trim(shift_id)                                              as shift_id,
        cast(courier_id as string)                                  as courier_id,

        -- Shift attributes
        trim(city)                                                  as city,
        lower(trim(vehicle_type))                                   as vehicle_type,

        -- Timestamps (handles single-digit hours like '2026-10-01 9:00:00')
        to_timestamp(shift_start_ts)                                as shift_start_ts,
        to_timestamp(shift_end_ts)                                  as shift_end_ts,

        -- Compensation & incentives
        cast(base_hourly_rate as decimal(10, 2))                    as base_hourly_rate,
        cast(peak_bonus_per_order as decimal(10, 2))                as peak_bonus_per_order,

        -- Lineage metadata
        current_timestamp()                                         as _dbt_loaded_at
    from source
    where shift_id is not null
      and shift_end_ts is not null
),

deduplicated as (
    select *
    from renamed
    qualify row_number() over (
        partition by shift_id
        order by shift_start_ts desc nulls last
    ) = 1
)

select * from deduplicated