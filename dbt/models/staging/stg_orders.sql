WITH source_orders AS (
    SELECT
        order_id,
        customer_id,
        order_status,
        order_purchase_timestamp::timestamp AS order_purchased_at,
        order_delivered_customer_date::timestamp AS order_delivered_at,
        ROW_NUMBER() OVER (
            PARTITION BY order_id
            ORDER BY order_purchase_timestamp DESC NULLS LAST
        ) AS row_num
    FROM {{ source('raw_ecommerce', 'orders') }}
    WHERE order_id IS NOT NULL
)

SELECT
    order_id,
    customer_id,
    LOWER(TRIM(COALESCE(order_status, 'unknown'))) AS order_status,
    order_purchased_at,
    order_delivered_at
FROM source_orders
WHERE row_num = 1