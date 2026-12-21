{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('gsheets', 'restuarant_commission_contracts') }}
),

renamed as (
    select
        -- Primary & foreign keys
        trim(contract_id)                                           as contract_id,
        cast(restaurant_id as string)                               as restaurant_id,

        -- Contract attributes
        trim(restaurant_name)                                       as restaurant_name,
        cast(commission_pct as decimal(6, 4))                       as commission_pct,
        cast(coalesce(onboarding_fee, 0.00) as decimal(10, 2))      as onboarding_fee,

        -- Dates
        to_date(effective_from)                                     as effective_from,
        to_date(effective_to)                                       as effective_to,

        -- Lineage metadata
        _ingested_at,
        _source_sheet,
        ingest_date,
        current_timestamp()                                         as _dbt_loaded_at
    from source
    where contract_id is not null
),

deduplicated as (
    select *
    from renamed
    qualify row_number() over (
        partition by contract_id
        order by effective_from desc nulls last
    ) = 1
)

select * from deduplicated