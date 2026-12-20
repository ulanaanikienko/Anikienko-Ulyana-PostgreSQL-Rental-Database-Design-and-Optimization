-- Возврат последнего предмета по договору 2074 с откатом изменений.
BEGIN;
SET LOCAL TIME ZONE 'Europe/Moscow';

SELECT rental_id, status FROM rent.rentals WHERE rental_id = 2074 FOR UPDATE;

UPDATE rent.rental_items
SET returned_at = timestamptz '2026-12-01 09:00+03'
WHERE rental_id = 2074 AND equipment_id = 24 AND returned_at IS NULL;

SELECT e.inventory_no, i.issued_at, i.returned_at, i.daily_rate,
       rent.billable_days(i.issued_at, i.returned_at) AS billed_days,
       i.daily_rate * rent.billable_days(i.issued_at, i.returned_at) AS line_rub
FROM rent.rental_items i
JOIN rent.equipment e USING (equipment_id)
WHERE i.rental_id = 2074
ORDER BY e.inventory_no;

INSERT INTO rent.payments (payment_id, rental_id, paid_at, method, amount)
SELECT 1000000100, rental_id, timestamptz '2026-12-01 09:03+03', 'card',
       sum(daily_rate * rent.billable_days(issued_at, returned_at))
FROM rent.rental_items WHERE rental_id = 2074
GROUP BY rental_id;

UPDATE rent.rentals SET status = 'closed' WHERE rental_id = 2074;
SET CONSTRAINTS ALL IMMEDIATE;

SELECT r.rental_id, r.status, p.method, p.amount AS paid_rub
FROM rent.rentals r JOIN rent.payments p USING (rental_id)
WHERE r.rental_id = 2074;

ROLLBACK;
