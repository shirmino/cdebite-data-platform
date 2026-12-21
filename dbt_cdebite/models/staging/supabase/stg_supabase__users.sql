{{
    config(
        materialized='view'
    )
}}

with source as (
    select * from {{ source('supabase', 'users') }}
),

renamed as (
    select
        -- Primary key
        cast(user_id as string)                                     as user_id,

        -- Identity & contact
        trim(
            regexp_replace(
                regexp_replace(full_name, '^(Mr\\.|Mrs\\.|Ms\\.|Dr\\.)\\s+', ''),
                '\\s+(MD|DDS|PhD|Jr\\.|Sr\\.)$', ''
            )
        )                                                           as full_name,
        lower(trim(email))                                          as email,
        regexp_replace(
            regexp_replace(split(phone_number, 'x')[0], '^(\\+1|001)-?', ''),
            '[^0-9]', ''
        )                                                           as phone_number,
        trim(city)                                                  as city,
        lower(trim(account_status))                                 as account_status,

        -- Timestamps
        signup_at,
        updated_at,

        -- Lineage metadata
        _ingested_at,
        _source_table,
        ingest_date,
        current_timestamp()                                         as _dbt_loaded_at
    from source
    where user_id is not null
),

deduplicated as (
    select *
    from renamed
    qualify row_number() over (
        partition by user_id
        order by updated_at desc nulls last, signup_at desc nulls last
    ) = 1
)

select * from deduplicated