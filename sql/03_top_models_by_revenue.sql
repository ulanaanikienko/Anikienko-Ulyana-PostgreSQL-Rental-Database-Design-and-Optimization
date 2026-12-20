-- Пять моделей по выручке за день оплаты. Суммы считаются по отдельным выдачам.
CREATE OR REPLACE FUNCTION rent.top_models(p_day date)
RETURNS TABLE (brand_name text, model_name text, times_rented bigint, revenue_rub numeric)
LANGUAGE sql STABLE AS $query$
    WITH model_totals AS (
        SELECT e.model_id, count(*) AS times_rented,
               sum(i.daily_rate * rent.billable_days(i.issued_at, i.returned_at)) AS revenue_rub
        FROM rent.payments p
        INNER JOIN rent.rental_items i ON i.rental_id = p.rental_id
        INNER JOIN rent.equipment e ON e.equipment_id = i.equipment_id
        WHERE p.paid_at >= p_day::timestamp AT TIME ZONE 'Europe/Moscow'
          AND p.paid_at < (p_day + 1)::timestamp AT TIME ZONE 'Europe/Moscow'
        GROUP BY e.model_id
    )
    SELECT b.brand_name, m.model_name, t.times_rented, t.revenue_rub
    FROM model_totals t
    INNER JOIN rent.models m ON m.model_id = t.model_id
    INNER JOIN rent.brands b ON b.brand_id = m.brand_id
    ORDER BY t.revenue_rub DESC, t.times_rented DESC, t.model_id
    LIMIT 5
$query$;

SELECT * FROM rent.top_models(DATE '2026-11-28');
