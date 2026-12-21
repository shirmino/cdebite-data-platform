{{
    config(
        materialized='table'
    )
}}

with couriers as (
    select * from {{ ref('stg_supabase__couriers') }}
),

shift_stats as (
    select
        courier_id,
        count(shift_id)                                             as total_shifts,
        sum(shift_duration_hours)                                   as total_shift_hours,
        sum(estimated_base_pay)                                     as total_estimated_base_pay,
        sum(total_gps_pings)                                        as total_gps_pings
    from {{ ref('int_courier_shift_activity') }}
    group by 1
)

select
    c.courier_id,
    c.full_name,
    c.phone_number,
    c.city,
    c.vehicle_type,
    c.created_at,
    coalesce(ss.total_shifts, 0)                                    as total_shifts,
    cast(coalesce(ss.total_shift_hours, 0.00) as decimal(10, 2))    as total_shift_hours,
    cast(coalesce(ss.total_estimated_base_pay, 0.00) as decimal(12, 2)) as total_estimated_base_pay,
    coalesce(ss.total_gps_pings, 0)                                 as total_gps_pings,
    current_timestamp()                                             as _dbt_loaded_at
from couriers c
left join shift_stats ss
    on c.courier_id = ss.courier_id