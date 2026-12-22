with source as (
    select * from {{ source('supabase', 'orders') }}
),

deduplicated as (
    select
        *,
        row_number() over (
            partition by order_id
            order by _ingested_at desc
        ) as _row_num
    from source
)

select
    cast(order_id as string) as order_id,
    cast(user_id as string) as user_id,
    cast(restaurant_id as string) as restaurant_id,
    {{ clean_string('courier_id') }} as courier_id,
    {{ clean_upper('promo_code') }} as promo_code,
    cast(subtotal_amount as decimal(12, 2)) as subtotal_amount,
    cast(discount_amount as decimal(12, 2)) as discount_amount,
    cast(total_amount as decimal(12, 2)) as total_amount,
    cast(
        greatest(total_amount - (subtotal_amount - discount_amount), 0.00)
        as decimal(12, 2)
    ) as derived_delivery_fee,
    lower(trim(order_status)) as order_status,
    cast(placed_at as timestamp) as placed_at,
    cast(preparing_at as timestamp) as preparing_at,
    cast(picked_up_at as timestamp) as picked_up_at,
    cast(delivered_at as timestamp) as delivered_at,
    cast(cancelled_at as timestamp) as cancelled_at,
    cast(updated_at as timestamp) as updated_at,
    cast(_ingested_at as timestamp) as _ingested_at
from deduplicated
where _row_num = 1