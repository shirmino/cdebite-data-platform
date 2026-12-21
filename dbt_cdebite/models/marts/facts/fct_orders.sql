{{
    config(
        materialized='table'
    )
}}

select
    order_id,
    user_id,
    restaurant_id,
    order_status,
    placed_at,
    cast(placed_at as date)                                         as order_date,
    promo_code,
    campaign_promo_id,
    campaign_name,
    order_line_count,
    total_item_quantity,
    subtotal_amount,
    discount_amount,
    total_amount,
    is_paid,
    successful_payment_method,
    payment_attempt_count,
    gross_paid_amount,
    total_refund_amount,
    net_paid_amount,
    has_dispute,
    latest_dispute_status,
    contract_id,
    commission_pct,
    estimated_commission_amount,
    current_timestamp()                                             as _dbt_loaded_at
from {{ ref('int_orders_enriched') }}