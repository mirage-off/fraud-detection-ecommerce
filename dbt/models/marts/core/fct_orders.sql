WITH payments_by_order AS (
    SELECT
        order_id,
        SUM(payment_amount) AS total_payment_amount,
        MAX(payment_installments) AS max_installments,
        COUNT(*) AS payment_count,
        BOOL_OR(is_negative_amount) AS has_negative_payment
    FROM {{ ref('stg_payments') }}
    GROUP BY order_id
)

SELECT
    o.order_id,
    o.customer_id,
    o.order_status,
    o.order_purchased_at,
    o.order_delivered_at,
    CASE
        WHEN o.order_delivered_at IS NOT NULL AND o.order_purchased_at IS NOT NULL
        THEN EXTRACT(EPOCH FROM (o.order_delivered_at - o.order_purchased_at)) / 86400.0
        ELSE NULL
    END AS delivery_days,
    COALESCE(p.total_payment_amount, 0) AS total_payment_amount,
    COALESCE(p.max_installments, 0) AS max_installments,
    COALESCE(p.payment_count, 0) AS payment_count,
    COALESCE(p.has_negative_payment, FALSE) AS has_negative_payment
FROM {{ ref('stg_orders') }} AS o
LEFT JOIN payments_by_order AS p
    ON o.order_id = p.order_id