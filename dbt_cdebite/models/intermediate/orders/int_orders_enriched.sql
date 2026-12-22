{{
    config(
        materialized='view'
    )
}}

with orders as (
    select * from {{ ref('stg_supabase__orders') }}
),

order_items_agg as (
    select
        order_id,
        count(order_item_id)                                        as order_line_count,
        sum(quantity)                                               as total_item_quantity,
        sum(line_total)                                             as items_line_total
    from {{ ref('stg_supabase__order_items') }}
    group by 1
),

order_payments as (
    select * from {{ ref('int_order_payments') }}
),

promos as (
    select * from {{ ref('stg_gsheets__marketing_campaigns_promos') }}
),

contracts as (
    select * from {{ ref('stg_gsheets__restaurant_commission_contracts') }}
),

enriched as (
    select
        -- Order identifiers
        o.order_id,
        o.user_id,
        o.restaurant_id,
        o.courier_id,
        o.order_status,
        o.promo_code,

        -- Lifecycle timestamps
        o.placed_at,
        o.preparing_at,
        o.picked_up_at,
        o.delivered_at,
        o.cancelled_at,

        -- Item rollups
        coalesce(oi.order_line_count, 0)                            as order_line_count,
        coalesce(oi.total_item_quantity, 0)                         as total_item_quantity,
        cast(coalesce(oi.items_line_total, 0.00) as decimal(10, 2)) as items_line_total,

        -- Order financials
        o.subtotal_amount,
        o.discount_amount,
        o.derived_delivery_fee,
        o.total_amount,

        -- Payment & refund enrichment
        coalesce(op.is_paid, false)                                 as is_paid,
        op.successful_payment_method,
        op.payment_attempt_count,
        coalesce(op.gross_paid_amount, 0.00)                        as gross_paid_amount,
        coalesce(op.total_refund_amount, 0.00)                      as total_refund_amount,
        coalesce(op.net_paid_amount, 0.00)                          as net_paid_amount,
        coalesce(op.has_dispute, false)                             as has_dispute,
        op.latest_dispute_status,

        -- Promo / campaign enrichment
        p.campaign_promo_id,
        p.campaign_name,
        p.discount_type                                             as promo_discount_type,
        p.discount_value                                            as promo_discount_value,

        -- Commission contract enrichment
        c.contract_id,
        c.commission_pct,
        cast(
            coalesce(o.subtotal_amount * (c.commission_pct / 100.0), 0.00)
            as decimal(10, 2)
        )                                                           as estimated_commission_amount,

        current_timestamp()                                         as _dbt_loaded_at
    from orders o
    left join order_items_agg oi
        on o.order_id = oi.order_id
    left join order_payments op
        on o.order_id = op.order_id
    left join promos p
        on o.promo_code = p.promo_code
        and cast(o.placed_at as date) between p.start_date and p.end_date
    left join contracts c
        on o.restaurant_id = c.restaurant_id
        and cast(o.placed_at as date) between c.effective_from and coalesce(c.effective_to, cast('9999-12-31' as date))
),

deduplicated as (
    select *
    from enriched
    qualify row_number() over (
        partition by order_id
        order by placed_at desc nulls last
    ) = 1
)

select * from deduplicated