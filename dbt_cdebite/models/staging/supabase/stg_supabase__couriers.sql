with source as (
    select * from {{ source('supabase', 'couriers') }}
),

deduplicated as (
    select
        *,
        row_number() over (
            partition by courier_id
            order by _ingested_at desc
        ) as _row_num
    from source
)

select
    cast(courier_id as string) as courier_id,
    trim(full_name) as full_name,
    trim(phone_number) as phone_number,
    trim(city) as city,
    lower(trim(vehicle_type)) as vehicle_type,
    cast(created_at as timestamp) as created_at,
    cast(ingest_date as date) as ingest_date,
    _source_table,
    cast(_ingested_at as timestamp) as _ingested_at
from deduplicated
where _row_num = 1