-- Календарь сохраняет месяцы без выручки для сравнения через LAG.
WITH months AS (
    SELECT d::date AS month_start
    FROM generate_series(timestamp '2026-06-01', timestamp '2026-11-01',
                         interval '1 month') AS g(d)
), income AS (
    SELECT m.category_id,
           date_trunc('month', p.paid_at AT TIME ZONE 'Europe/Moscow')::date AS month_start,
           sum(i.daily_rate * rent.billable_days(i.issued_at, i.returned_at)) AS rub
    FROM rent.payments p
    JOIN rent.rental_items i USING (rental_id)
    JOIN rent.equipment e USING (equipment_id)
    JOIN rent.models m USING (model_id)
    WHERE p.paid_at >= timestamptz '2026-06-01 00:00+03'
      AND p.paid_at <  timestamptz '2026-12-01 00:00+03'
    GROUP BY m.category_id, month_start
), monthly AS (
    SELECT c.category_id, c.category_name, d.month_start, coalesce(i.rub, 0) AS rub
    FROM rent.categories c CROSS JOIN months d
    LEFT JOIN income i ON i.category_id = c.category_id AND i.month_start = d.month_start
)
SELECT category_name, month_start, rub AS revenue_rub,
       lag(rub) OVER series AS prev_month_rub,
       rub - lag(rub) OVER series AS change_rub,
       sum(rub) OVER (series ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS cumulative_rub,
       dense_rank() OVER (PARTITION BY month_start ORDER BY rub DESC) AS month_rank
FROM monthly
WINDOW series AS (PARTITION BY category_id ORDER BY month_start)
ORDER BY category_id, month_start;
