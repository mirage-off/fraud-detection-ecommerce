WITH source_products AS (
    SELECT
        product_id,
        product_category_name,
        product_name_lenght::int AS product_name_length,
        product_description_lenght::int AS product_description_length,
        product_photos_qty::int AS product_photos_qty,
        product_weight_g::numeric(12, 2) AS product_weight_g,
        product_length_cm::numeric(12, 2) AS product_length_cm,
        product_height_cm::numeric(12, 2) AS product_height_cm,
        product_width_cm::numeric(12, 2) AS product_width_cm,
        ROW_NUMBER() OVER (
            PARTITION BY product_id
            ORDER BY
                CASE WHEN product_category_name IS NOT NULL THEN 1 ELSE 0 END DESC,
                product_photos_qty DESC NULLS LAST
        ) AS row_num
    FROM {{ source('raw_ecommerce', 'products') }}
    WHERE product_id IS NOT NULL
)

SELECT
    product_id,
    LOWER(TRIM(COALESCE(product_category_name, 'unknown'))) AS product_category,
    COALESCE(product_name_length, 0) AS product_name_length,
    COALESCE(product_description_length, 0) AS product_description_length,
    COALESCE(product_photos_qty, 0) AS product_photos_qty,
    product_weight_g,
    product_length_cm,
    product_height_cm,
    product_width_cm,
    (
        product_weight_g <= 0
        OR product_length_cm <= 0
        OR product_height_cm <= 0
        OR product_width_cm <= 0
    ) AS has_invalid_dimensions
FROM source_products
WHERE row_num = 1