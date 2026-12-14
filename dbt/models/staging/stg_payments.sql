WITH source_payments AS (
    SELECT
        order_id,
        payment_sequential::int AS payment_sequence,
        payment_type,
        payment_installments::int AS payment_installments,
        payment_value::numeric(12, 2) AS payment_amount,
        ROW_NUMBER() OVER (
            PARTITION BY order_id, payment_sequential
            ORDER BY _ingested_at DESC NULLS LAST
        ) AS row_num
    FROM {{ source('raw_ecommerce', 'payments') }}
    WHERE order_id IS NOT NULL
)

SELECT
    order_id,
    payment_sequence,
    LOWER(TRIM(COALESCE(payment_type, 'unknown'))) AS payment_type,
    payment_installments,
    payment_amount,
    (payment_amount < 0) AS is_negative_amount,
    (
        payment_sequence < 1
        OR payment_installments < 0
    ) AS has_invalid_payment_terms
FROM source_payments
WHERE row_num = 1