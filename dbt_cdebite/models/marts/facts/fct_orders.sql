{{
    config(
        materialized='table'
    )
}}

select
    order_id,
    user_id,
    restaurant_id,
    courier_id,
    order_status,
    placed_at,
    preparing_at,
    picked_up_at,
    delivered_at,
    cancelled_at,
    cast(placed_at as date)                                         as order_date,
    -- Delivery delay stage durations (minutes)
    timestampdiff(minute, placed_at, preparing_at)                  as confirm_to_prep_mins,
    timestampdiff(minute, preparing_at, picked_up_at)               as restaurant_prep_mins,
    timestampdiff(minute, picked_up_at, delivered_at)               as courier_transit_mins,
    timestampdiff(minute, placed_at, delivered_at)                  as total_delivery_mins,
    promo_code,
    campaign_promo_id,
    campaign_name,
    order_line_count,
    total_item_quantity,
    subtotal_amount,
    discount_amount,
    derived_delivery_fee,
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
    -- Pre-courier contribution margin (commission + delivery fee - discounts - refunds)
    cast(
        coalesce(estimated_commission_amount, 0.00)
        + coalesce(derived_delivery_fee, 0.00)
        - coalesce(discount_amount, 0.00)
        - coalesce(total_refund_amount, 0.00)
        as decimal(12, 2)
    )                                                               as gross_contribution_margin,
    current_timestamp()                                             as _dbt_loaded_at
from {{ ref('int_orders_enriched') }}