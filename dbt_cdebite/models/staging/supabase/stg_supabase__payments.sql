{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('supabase', 'payments') }}
),

renamed as (
    select
        -- Primary & foreign keys
        cast(payment_id as string)                                  as payment_id,
        cast(order_id as string)                                    as order_id,

        -- Payment attributes
        lower(trim(payment_method))                                 as payment_method,
        lower(trim(payment_status))                                 as payment_status,
        cast(amount as decimal(10, 2))                              as amount,
        upper(trim(coalesce(currency, 'USD')))                      as currency,
        trim(provider_txn_ref)                                      as provider_txn_ref,
        cast(attempt_number as int)                                 as attempt_number,

        -- Timestamps
        created_at,
        updated_at,

        -- Lineage metadata
        _ingested_at,
        _source_table,
        ingest_date,
        current_timestamp()                                         as _dbt_loaded_at
    from source
    where payment_id is not null
),

deduplicated as (
    select *
    from renamed
    qualify row_number() over (
        partition by payment_id
        order by updated_at desc nulls last, created_at desc nulls last
    ) = 1
)

select * from deduplicated