{{
    config(
        materialized='table'
    )
}}

with users as (
    select * from {{ ref('stg_supabase__users') }}
),

order_stats as (
    select
        user_id,
        count(order_id)                                             as lifetime_order_count,
        sum(total_amount)                                           as lifetime_gross_spend,
        sum(net_paid_amount)                                        as lifetime_net_spend,
        min(placed_at)                                              as first_order_at,
        max(placed_at)                                              as last_order_at
    from {{ ref('int_orders_enriched') }}
    group by 1
)

select
    u.user_id,
    u.full_name,
    u.email,
    u.phone_number,
    u.city,
    u.account_status,
    u.signup_at,
    coalesce(os.lifetime_order_count, 0)                            as lifetime_order_count,
    cast(coalesce(os.lifetime_gross_spend, 0.00) as decimal(12, 2)) as lifetime_gross_spend,
    cast(coalesce(os.lifetime_net_spend, 0.00) as decimal(12, 2))   as lifetime_net_spend,
    os.first_order_at,
    os.last_order_at,
    u.updated_at,
    current_timestamp()                                             as _dbt_loaded_at
from users u
left join order_stats os
    on u.user_id = os.user_id