{{
    config(
        materialized='table'
    )
}}

with restaurants as (
    select * from {{ ref('stg_supabase__restaurants') }}
),

order_stats as (
    select
        restaurant_id,
        count(order_id)                                             as total_orders,
        sum(subtotal_amount)                                        as total_gmv,
        sum(estimated_commission_amount)                            as total_commission_earned,
        min(placed_at)                                              as first_order_at,
        max(placed_at)                                              as last_order_at
    from {{ ref('int_orders_enriched') }}
    group by 1
)

select
    r.restaurant_id,
    r.restaurant_name,
    r.cuisine_type,
    r.city,
    r.street_address,
    r.latitude,
    r.longitude,
    r.avg_prep_time_mins,
    r.is_active,
    coalesce(os.total_orders, 0)                                    as total_orders,
    cast(coalesce(os.total_gmv, 0.00) as decimal(12, 2))            as total_gmv,
    cast(coalesce(os.total_commission_earned, 0.00) as decimal(12, 2)) as total_commission_earned,
    os.first_order_at,
    os.last_order_at,
    r.created_at,
    r.updated_at,
    current_timestamp()                                             as _dbt_loaded_at
from restaurants r
left join order_stats os
    on r.restaurant_id = os.restaurant_id