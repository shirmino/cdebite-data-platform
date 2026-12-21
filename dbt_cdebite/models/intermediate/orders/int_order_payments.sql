{{
    config(
        materialized='view'
    )
}}

with payments as (
    select * from {{ ref('stg_supabase__payments') }}
),

disputes as (
    select * from {{ ref('stg_gsheets__support_refunds_disputes') }}
),

payments_agg as (
    select
        order_id,
        count(payment_id)                                           as payment_attempt_count,
        sum(case when payment_status = 'succeeded' then 1 else 0 end) as succeeded_payment_count,
        sum(case when payment_status = 'failed' then 1 else 0 end)    as failed_payment_count,
        sum(case when payment_status = 'succeeded' then amount else 0.00 end) as gross_paid_amount,
        max(case when payment_status = 'succeeded' then payment_method end)   as successful_payment_method,
        max(case when payment_status = 'succeeded' then currency end)         as currency,
        max(case when payment_status = 'succeeded' then created_at end)       as last_succeeded_payment_at,
        max(case when payment_status = 'succeeded' then true else false end)  as is_paid
    from payments
    group by 1
),

disputes_agg as (
    select
        order_id,
        count(ticket_id)                                            as dispute_ticket_count,
        sum(coalesce(refund_amount, 0.00))                          as total_refund_amount,
        max(status)                                                 as latest_dispute_status,
        max(created_at)                                             as last_dispute_created_at
    from disputes
    group by 1
),

joined as (
    select
        coalesce(p.order_id, d.order_id)                            as order_id,

        -- Payment attempt metrics
        coalesce(p.payment_attempt_count, 0)                        as payment_attempt_count,
        coalesce(p.succeeded_payment_count, 0)                      as succeeded_payment_count,
        coalesce(p.failed_payment_count, 0)                         as failed_payment_count,
        coalesce(p.is_paid, false)                                  as is_paid,
        p.successful_payment_method,
        coalesce(p.currency, 'USD')                                 as currency,
        p.last_succeeded_payment_at,

        -- Financials
        cast(coalesce(p.gross_paid_amount, 0.00) as decimal(10, 2)) as gross_paid_amount,
        cast(coalesce(d.total_refund_amount, 0.00) as decimal(10, 2)) as total_refund_amount,
        cast(
            coalesce(p.gross_paid_amount, 0.00) - coalesce(d.total_refund_amount, 0.00)
            as decimal(10, 2)
        )                                                           as net_paid_amount,

        -- Dispute metrics
        coalesce(d.dispute_ticket_count, 0)                         as dispute_ticket_count,
        case when coalesce(d.dispute_ticket_count, 0) > 0 then true else false end as has_dispute,
        d.latest_dispute_status,
        d.last_dispute_created_at,

        current_timestamp()                                         as _dbt_loaded_at
    from payments_agg p
    full outer join disputes_agg d
        on p.order_id = d.order_id
)

select * from joined