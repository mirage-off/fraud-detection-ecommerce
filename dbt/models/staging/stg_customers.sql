WITH source_customers AS (
    SELECT
        customer_id,
        customer_unique_id,
        LPAD(customer_zip_code_prefix::text, 5, '0') AS customer_zip_code_prefix,
        customer_city,
        customer_state,
        ROW_NUMBER() OVER (
            PARTITION BY customer_id
            ORDER BY _ingested_at DESC NULLS LAST,
                    customer_unique_id ASC NULLS LAST
        ) AS row_num
    FROM {{ source('raw_ecommerce', 'customers') }}
    WHERE customer_id IS NOT NULL
)

SELECT
    customer_id,
    customer_unique_id,
    customer_zip_code_prefix,
    LOWER(TRIM(COALESCE(customer_city, 'unknown'))) AS customer_city,
    UPPER(TRIM(customer_state, NULL)) AS customer_state
FROM source_customers
WHERE row_num = 1
