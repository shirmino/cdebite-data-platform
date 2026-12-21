{{
    config(
        materialized='view'
    )
}}

with shifts as (
    select * from {{ ref('stg_gsheets__courier_shifts_incentives') }}
),

couriers as (
    select * from {{ ref('stg_supabase__couriers') }}
),

pings as (
    select * from {{ ref('stg_telemetry__driver_gps_pings') }}
),

shift_pings as (
    select
        s.shift_id,
        count(p.ping_id)                                            as total_gps_pings,
        count(distinct p.order_id)                                  as distinct_orders_pinged,
        cast(avg(p.speed_kmh) as decimal(6, 2))                     as avg_speed_kmh,
        cast(max(p.speed_kmh) as decimal(6, 2))                     as max_speed_kmh,
        cast(avg(p.battery_pct) as decimal(5, 2))                   as avg_battery_pct,
        min(p.ping_ts)                                              as first_ping_at,
        max(p.ping_ts)                                              as last_ping_at
    from shifts s
    left join pings p
        on s.courier_id = p.courier_id
        and p.ping_ts between s.shift_start_ts and s.shift_end_ts
    group by 1
),

final as (
    select
        -- Identifiers
        s.shift_id,
        s.courier_id,
        c.full_name                                                 as courier_name,

        -- Shift attributes
        s.city,
        s.vehicle_type,
        s.shift_start_ts,
        s.shift_end_ts,
        cast(
            (unix_timestamp(s.shift_end_ts) - unix_timestamp(s.shift_start_ts)) / 3600.0
            as decimal(6, 2)
        )                                                           as shift_duration_hours,

        -- Compensation
        s.base_hourly_rate,
        s.peak_bonus_per_order,
        cast(
            ((unix_timestamp(s.shift_end_ts) - unix_timestamp(s.shift_start_ts)) / 3600.0)
            * s.base_hourly_rate
            as decimal(10, 2)
        )                                                           as estimated_base_pay,

        -- Telemetry activity during shift
        coalesce(sp.total_gps_pings, 0)                             as total_gps_pings,
        coalesce(sp.distinct_orders_pinged, 0)                      as distinct_orders_pinged,
        sp.avg_speed_kmh,
        sp.max_speed_kmh,
        sp.avg_battery_pct,
        sp.first_ping_at,
        sp.last_ping_at,

        current_timestamp()                                         as _dbt_loaded_at
    from shifts s
    left join couriers c
        on s.courier_id = c.courier_id
    left join shift_pings sp
        on s.shift_id = sp.shift_id
)

select * from final