CREATE TABLE public.retail_purchases (
	invoice_no   text,
	stock_code   text,
	description  text,
    quantity     integer,
    invoice_date timestamp,
    unit_price   numeric,
    customer_id  numeric,
    country      text,
    line_amount  numeric
);

select count(*) as row_count, sum(line_amount) AS total_purchases_gbp
from public.retail_purchases;

CREATE OR REPLACE VIEW public.retail_orders AS
SELECT invoice_no, customer_id, invoice_date, country,
    	SUM(line_amount) AS order_amount
FROM public.retail_purchases
GROUP BY invoice_no, customer_id, invoice_date, country;

SELECT
    COUNT(*) AS order_rows,
    COUNT(DISTINCT invoice_no) AS unique_invoices,
    SUM(order_amount) AS total_purchases_gbp
FROM public.retail_orders;

CREATE OR REPLACE VIEW public.retail_ranked_orders AS
SELECT
    invoice_no,
    customer_id,
    invoice_date,
    country,
    order_amount,
    ROW_NUMBER() OVER (
        PARTITION BY customer_id
        ORDER BY invoice_date, invoice_no
    ) AS order_number
FROM public.retail_orders;

SELECT customer_id, invoice_no, invoice_date, order_number
FROM public.retail_ranked_orders
WHERE order_number IN (1, 2)
ORDER BY customer_id, order_number
LIMIT 20;

SELECT
    customer_id,
    MAX(invoice_date) FILTER (WHERE order_number = 1) AS first_order_date,
    MAX(invoice_date) FILTER (WHERE order_number = 2) AS second_order_date,
    MAX(country) FILTER (WHERE order_number = 1) AS first_order_country
FROM public.retail_ranked_orders
WHERE order_number IN (1, 2)
GROUP BY customer_id
ORDER BY customer_id
LIMIT 20;

WITH customer_orders AS (
    SELECT
        customer_id,
        MAX(invoice_date) FILTER (WHERE order_number = 1) AS first_order_date,
        MAX(invoice_date) FILTER (WHERE order_number = 2) AS second_order_date,
        MAX(country) FILTER (WHERE order_number = 1) AS first_order_country
    FROM public.retail_ranked_orders
    WHERE order_number IN (1, 2)
    GROUP BY customer_id
)

SELECT
    customer_id,
    first_order_country,
    first_order_date,
    second_order_date,
    second_order_date::date - first_order_date::date AS days_to_second_order,
    CASE
        WHEN second_order_date <= first_order_date + INTERVAL '90 days' THEN 1
        ELSE 0
    END AS repeat_90d
FROM customer_orders
WHERE first_order_date + INTERVAL '90 days' <= (
    SELECT MAX(invoice_date)
    FROM public.retail_orders
)
ORDER BY customer_id
LIMIT 20;


WITH customer_orders AS (
    SELECT
        customer_id,
        MAX(invoice_date) FILTER (WHERE order_number = 1) AS first_order_date,
        MAX(invoice_date) FILTER (WHERE order_number = 2) AS second_order_date,
        MAX(country) FILTER (WHERE order_number = 1) AS first_order_country
    FROM public.retail_ranked_orders
    WHERE order_number IN (1, 2)
    GROUP BY customer_id
),
customer_90d AS (
    SELECT
        customer_id,
		first_order_date,
		EXTRACT(EPOCH FROM (second_order_date - first_order_date)) / 86400
    	AS days_to_second_order,
        CASE
            WHEN first_order_country = 'United Kingdom' THEN 'Великобритания'
            ELSE 'Остальные страны'
        END AS country_group,
        CASE
            WHEN second_order_date <= first_order_date + INTERVAL '90 days' THEN 1
            ELSE 0
        END AS repeat_90d
    FROM customer_orders
    WHERE first_order_date + INTERVAL '90 days' <= (
        SELECT MAX(invoice_date)
        FROM public.retail_orders
    )
      AND first_order_country IS NOT NULL
)
SELECT
    customer_id,
    country_group,
    repeat_90d,
    days_to_second_order
FROM customer_90d
ORDER BY customer_id;


WITH customer_orders AS (
    SELECT
        customer_id,
        MAX(invoice_date) FILTER (WHERE order_number = 1) AS first_order_date,
        MAX(invoice_date) FILTER (WHERE order_number = 2) AS second_order_date,
        MAX(country) FILTER (WHERE order_number = 1) AS first_order_country
    FROM public.retail_ranked_orders
    WHERE order_number IN (1, 2)
    GROUP BY customer_id
),
customer_90d AS (
    SELECT
        first_order_date,
        second_order_date,
        CASE
            WHEN first_order_country = 'United Kingdom' THEN 'Великобритания'
            ELSE 'Остальные страны'
        END AS country_group
    FROM customer_orders
    WHERE first_order_date + INTERVAL '90 days' <= (
        SELECT MAX(invoice_date)
        FROM public.retail_orders
    )
      AND first_order_country IS NOT NULL
)
SELECT
    c.country_group,
    d.day_number,
    COUNT(*) FILTER (
        WHERE c.second_order_date <= c.first_order_date
                                    + d.day_number * INTERVAL '1 day'
    )::numeric / COUNT(*) AS repeat_rate
FROM customer_90d AS c
CROSS JOIN generate_series(0, 90) AS d(day_number)
GROUP BY c.country_group, d.day_number
ORDER BY c.country_group, d.day_number;

SELECT invoice_no, invoice_date, order_amount
FROM public.retail_orders
ORDER BY invoice_date, invoice_no;