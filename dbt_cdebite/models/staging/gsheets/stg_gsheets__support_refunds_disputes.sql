{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('gsheets', 'support_refunds_disputes') }}
),

renamed as (
    select
        -- Primary & foreign keys
        trim(ticket_id)                                             as ticket_id,
        cast(order_id as string)                                    as order_id,

        -- Dispute attributes
        trim(reason)                                                as reason,
        cast(coalesce(refund_amount, 0.00) as decimal(10, 2))       as refund_amount,
        lower(trim(status))                                         as status,

        -- Timestamps
        to_timestamp(created_at)                                    as created_at,

        -- Lineage metadata
        _ingested_at,
        _source_sheet,
        ingest_date,
        current_timestamp()                                         as _dbt_loaded_at
    from source
    where ticket_id is not null
),

deduplicated as (
    select *
    from renamed
    qualify row_number() over (
        partition by ticket_id
        order by created_at desc nulls last
    ) = 1
)

select * from deduplicated