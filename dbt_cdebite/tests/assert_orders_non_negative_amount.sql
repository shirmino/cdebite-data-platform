select
    order_id,
    total_amount
from {{ ref('stg_supabase__orders') }}
where total_amount < 0