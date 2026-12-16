WITH orders_enriched AS (
    SELECT
        f.order_id,
        f.customer_id,
        c.customer_unique_id,
        c.customer_state,
        f.order_status,
        f.order_purchased_at,
        f.order_delivered_at,
        f.delivery_days,
        f.total_payment_amount,
        f.max_installments,
        f.payment_count,
        f.has_negative_payment,
        AVG(f.total_payment_amount) OVER (
            PARTITION BY COALESCE(c.customer_unique_id, f.customer_id)
        ) AS avg_customer_amount,
        COUNT(*) OVER (
            PARTITION BY COALESCE(c.customer_unique_id, f.customer_id)
            ORDER BY f.order_purchased_at
            RANGE BETWEEN INTERVAL '15 minutes' PRECEDING AND CURRENT ROW
        ) AS orders_in_15m
    FROM {{ ref('fct_orders') }} AS f
    LEFT JOIN {{ ref('dim_customers') }} AS c
        ON f.customer_id = c.customer_id
),

flagged AS (
    SELECT
        *,
        (has_negative_payment OR total_payment_amount < 0) AS flag_negative_amount,
        (
            avg_customer_amount > 0
            AND total_payment_amount > 3.0 * avg_customer_amount
            AND total_payment_amount > 100.0
        ) AS flag_high_amount_vs_history,
        (orders_in_15m >= 3) AS flag_rapid_burst,
        (
            delivery_days IS NOT NULL
            AND delivery_days < 0
        ) AS flag_negative_delivery_time
    FROM orders_enriched
)

SELECT
    order_id,
    customer_id,
    customer_unique_id,
    customer_state,
    order_status,
    order_purchased_at,
    total_payment_amount,
    ROUND(avg_customer_amount::numeric, 2) AS avg_customer_amount,
    orders_in_15m,
    flag_negative_amount,
    flag_high_amount_vs_history,
    flag_rapid_burst,
    flag_negative_delivery_time,
    (
        (CASE WHEN flag_negative_amount THEN 1 ELSE 0 END)
        + (CASE WHEN flag_high_amount_vs_history THEN 1 ELSE 0 END)
        + (CASE WHEN flag_rapid_burst THEN 1 ELSE 0 END)
        + (CASE WHEN flag_negative_delivery_time THEN 1 ELSE 0 END)
    ) AS risk_score
FROM flagged
WHERE
    flag_negative_amount
    OR flag_high_amount_vs_history
    OR flag_rapid_burst
    OR flag_negative_delivery_time