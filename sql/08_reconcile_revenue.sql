BEGIN ISOLATION LEVEL REPEATABLE READ;

CREATE TEMP TABLE rental_check ON COMMIT DROP AS
WITH source_items AS (
    SELECT r.rental_id, i.equipment_id, r.customer_id, r.employee_id,
           (p.paid_at AT TIME ZONE 'Europe/Moscow')::date AS payment_date,
           p.method, p.amount, i.daily_rate,
           rent.billable_days(i.issued_at, i.returned_at) AS billed_days
    FROM rent.rentals AS r
    LEFT JOIN rent.rental_items AS i ON i.rental_id = r.rental_id
    LEFT JOIN rent.payments AS p ON p.rental_id = r.rental_id
    WHERE r.status = 'closed'
)
SELECT COALESCE(s.rental_id, f.rental_id) AS rental_id,
       COUNT(s.equipment_id) AS source_items,
       COUNT(f.equipment_key) AS fact_items,
       SUM(s.billed_days) AS source_days,
       SUM(f.billed_days) AS fact_days,
       SUM(s.billed_days * s.daily_rate) AS source_amount,
       SUM(f.revenue) AS fact_amount,
       -- MAX учитывает платеж один раз, даже если в договоре несколько позиций.
       MAX(s.amount) AS paid_amount,
       bool_or(
           s.rental_id IS NULL OR f.rental_id IS NULL OR
           ROW(s.customer_id, s.employee_id, s.payment_date, s.method, s.billed_days, s.daily_rate)
           IS DISTINCT FROM
           ROW(f.customer_key, f.employee_key, d.calendar_date, f.method, f.billed_days, f.daily_rate)
       ) AS item_error
FROM source_items AS s
FULL JOIN mart.fact_rentals AS f
       ON f.rental_id = s.rental_id AND f.equipment_key = s.equipment_id
LEFT JOIN mart.dim_date AS d ON d.date_key = f.date_key
GROUP BY COALESCE(s.rental_id, f.rental_id);

SELECT COUNT(*) FILTER (WHERE source_items > 0) AS source_rentals,
       COUNT(*) FILTER (WHERE fact_items > 0) AS fact_rentals,
       COALESCE(SUM(source_items), 0) AS source_items,
       COALESCE(SUM(fact_items), 0) AS fact_items,
       COALESCE(SUM(source_days), 0) AS source_days,
       COALESCE(SUM(fact_days), 0) AS fact_days,
       COALESCE(SUM(source_amount), 0) AS source_rub,
       COALESCE(SUM(paid_amount), 0) AS paid_rub,
       COALESCE(SUM(fact_amount), 0) AS fact_rub
FROM rental_check;

-- Сверка по договорам исключает взаимную компенсацию ошибок.
DO $check$
DECLARE
    error_count bigint;
    first_bad_id bigint;
BEGIN
    SELECT COUNT(*), MIN(rental_id) INTO error_count, first_bad_id
    FROM rental_check
    WHERE item_error
       OR source_amount IS DISTINCT FROM paid_amount
       OR source_amount IS DISTINCT FROM fact_amount;

    IF error_count > 0 THEN
        RAISE EXCEPTION 'Договоров с расхождениями — %. Первый договор с ошибкой — %.',
                        error_count, first_bad_id;
    END IF;
END;
$check$;

WITH monthly AS (
    SELECT d.year_no, d.month_no, e.category_name,
           COUNT(*) AS items_rented,
           SUM(f.billed_days) AS billed_days,
           SUM(f.revenue) AS revenue_rub
    FROM mart.fact_rentals AS f
    JOIN mart.dim_date AS d ON d.date_key = f.date_key
    JOIN mart.dim_equipment AS e ON e.equipment_key = f.equipment_key
    GROUP BY d.year_no, d.month_no, e.category_name
)
SELECT year_no, month_no, category_name, items_rented, billed_days, revenue_rub,
       ROUND(100 * revenue_rub / SUM(revenue_rub) OVER (PARTITION BY year_no, month_no), 2)
           AS share_pct
FROM monthly
ORDER BY year_no, month_no, revenue_rub DESC, category_name;

COMMIT;
