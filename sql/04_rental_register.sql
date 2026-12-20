-- Выдачи сгруппированы до соединения с платежами, чтобы не дублировать договоры.
SELECT r.rental_id, c.full_name AS customer, e.full_name AS employee,
       r.status, coalesce(i.items, 0) AS items,
       coalesce(i.outstanding, 0) AS outstanding, coalesce(i.overdue, 0) AS overdue,
       i.next_due AT TIME ZONE 'Europe/Moscow' AS next_due_msk,
       p.method, p.amount AS paid_rub
FROM rent.rentals r
INNER JOIN rent.customers c ON c.customer_id = r.customer_id
INNER JOIN rent.employees e ON e.employee_id = r.employee_id
LEFT JOIN (
    SELECT rental_id, count(*) AS items,
           count(*) FILTER (WHERE returned_at IS NULL) AS outstanding,
           count(*) FILTER (WHERE returned_at IS NULL
                             AND due_at < timestamptz '2026-12-01 00:00+03') AS overdue,
           min(due_at) FILTER (WHERE returned_at IS NULL) AS next_due
    FROM rent.rental_items
    GROUP BY rental_id
) i ON i.rental_id = r.rental_id
LEFT JOIN rent.payments p ON p.rental_id = r.rental_id
WHERE r.created_at >= timestamptz '2026-11-29 00:00+03'
  AND r.created_at <  timestamptz '2026-12-01 00:00+03'
ORDER BY overdue DESC, next_due_msk NULLS LAST, r.rental_id;
