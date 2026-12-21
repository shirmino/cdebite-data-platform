{{
    config(
        materialized='table'
    )
}}

select
    shift_id,
    courier_id,
    city,
    vehicle_type,
    shift_start_ts,
    shift_end_ts,
    cast(shift_start_ts as date)                                    as shift_date,
    shift_duration_hours,
    base_hourly_rate,
    peak_bonus_per_order,
    estimated_base_pay,
    total_gps_pings,
    distinct_orders_pinged,
    avg_speed_kmh,
    max_speed_kmh,
    avg_battery_pct,
    first_ping_at,
    last_ping_at,
    current_timestamp()                                             as _dbt_loaded_at
from {{ ref('int_courier_shift_activity') }}