-- Учебные данные на 1 декабря 2026 года, 00:00 по Москве.
BEGIN;
SET LOCAL TIME ZONE 'Europe/Moscow';

INSERT INTO rent.categories (category_name) VALUES
    ('Велосипеды'), ('Самокаты'), ('Роликовые коньки'), ('Теннис'), ('Туризм');
INSERT INTO rent.brands (brand_name) VALUES
    ('Вираж'), ('Альта'), ('Вектор'), ('Исток'), ('Север');

INSERT INTO rent.models (category_id, brand_id, model_name, base_rate) VALUES
    (1, 1, 'Город 28',  900), (1, 2, 'Трасса 26', 1050), (1, 3, 'Парк 24', 750),
    (2, 1, 'Старт',     450), (2, 3, 'Спринт',    550), (2, 2, 'Мини',    350),
    (3, 2, 'Ритм',      400), (3, 3, 'Волна',     500), (3, 1, 'Пульс',   450),
    (4, 3, 'Сет',       250), (4, 4, 'Подача',    300), (4, 5, 'Корт',    350),
    (5, 5, 'Палатка 2', 850), (5, 4, 'Рюкзак 45', 400), (5, 5, 'Спальник', 500);

INSERT INTO rent.equipment (model_id, inventory_no)
SELECT 1 + (n * 7 + n / 25) % 15, 'INV-' || lpad(n::text, 4, '0')
FROM generate_series(1, 60) AS g(n) ORDER BY n;

INSERT INTO rent.employees (full_name, staff_no) VALUES
    ('Ксения Орлова', 'S01'), ('Юрий Власов', 'S02'), ('Софья Лукина', 'S03');

INSERT INTO rent.customers (full_name, phone)
SELECT 'Клиент ' || lpad(n::text, 4, '0'), '+7000' || lpad(n::text, 7, '0')
FROM generate_series(1, 360) AS g(n) ORDER BY n;

CREATE TEMP TABLE schedule ON COMMIT DROP AS
SELECT row_number() OVER (ORDER BY d, s) AS rid, d, s,
       timestamptz '2026-06-01 09:00:00+03' + d * interval '1 day'
           + (s - 1) * interval '35 minutes' AS created_at,
       (d * 17 + s * 31) % 41 = 0 AS cancelled
FROM generate_series(0, 182) AS days(d)
CROSS JOIN LATERAL generate_series(1,
    CASE WHEN d % 7 IN (5, 6) THEN 15 ELSE 9 + d % 3 END
) AS slots(s);

-- Один и тот же комплект используется раз в три дня, чтобы выдачи не пересекались.
CREATE TEMP TABLE issues ON COMMIT DROP AS
WITH picks AS (
    SELECT r.rid, r.d, r.s, j,
           CASE WHEN j = 0 THEN (r.d % 3) * 15 + r.s
                ELSE 45 + (r.d % 3) * 5 + r.s / 3 END AS equipment_id,
           r.created_at + (2 + 5 * j) * interval '1 minute' AS issued_at,
           (r.d * 3 + r.s * 7 + j * 5) % 10 AS duration_code
    FROM schedule r
    CROSS JOIN LATERAL generate_series(0, CASE WHEN r.s % 3 = 0 THEN 1 ELSE 0 END) AS extra(j)
    WHERE NOT r.cancelled
), timed AS (
    SELECT p.*, issued_at + interval '1 hour' *
        CASE WHEN duration_code < 6 THEN 1 + duration_code % 3
             WHEN duration_code < 8 THEN 24 ELSE 25 + j END AS planned_return
    FROM picks p
)
SELECT t.rid, t.equipment_id, t.issued_at, t.issued_at + interval '24 hours' AS due_at,
       CASE WHEN t.planned_return < timestamptz '2026-12-01 00:00+03'
                  AND NOT (t.d >= 181 AND t.s % 9 = 0 AND t.j = 0)
            THEN t.planned_return END AS returned_at,
       round(m.base_rate * CASE WHEN t.rid % 10 = 0 THEN 0.90 ELSE 1 END, 2) AS daily_rate
FROM timed t
JOIN rent.equipment e ON e.equipment_id = t.equipment_id
JOIN rent.models m ON m.model_id = e.model_id;

INSERT INTO rent.rentals (rental_id, customer_id, employee_id, created_at, status)
SELECT r.rid, 1 + (r.d * 163 + r.s * 23) % 360, 1 + (r.s + r.d) % 3, r.created_at,
       CASE WHEN r.cancelled THEN 'cancelled'
            WHEN a.is_open THEN 'active' ELSE 'closed' END
FROM schedule r
LEFT JOIN (SELECT rid, bool_or(returned_at IS NULL) AS is_open FROM issues GROUP BY rid) a
    ON a.rid = r.rid
ORDER BY r.rid;

-- После ручной нумерации договоров нужна синхронизация последовательности.
SELECT setval(pg_get_serial_sequence('rent.rentals','rental_id'), max(rental_id))
FROM rent.rentals;

INSERT INTO rent.rental_items (rental_id, equipment_id, issued_at, due_at, returned_at, daily_rate)
SELECT rid, equipment_id, issued_at, due_at, returned_at, daily_rate
FROM issues ORDER BY rid, equipment_id;

INSERT INTO rent.payments (rental_id, paid_at, method, amount)
SELECT i.rental_id, max(i.returned_at) + interval '3 minutes',
       CASE WHEN i.rental_id % 5 = 0 THEN 'cash'
            WHEN i.rental_id % 5 = 1 THEN 'sbp' ELSE 'card' END,
       sum(i.daily_rate * rent.billable_days(i.issued_at, i.returned_at))
FROM rent.rental_items i
JOIN rent.rentals r USING (rental_id)
WHERE r.status = 'closed'
GROUP BY i.rental_id ORDER BY i.rental_id;
COMMIT;

ANALYZE rent.categories;
ANALYZE rent.brands;
ANALYZE rent.models;
ANALYZE rent.equipment;
ANALYZE rent.customers;
ANALYZE rent.employees;
ANALYZE rent.rentals;
ANALYZE rent.rental_items;
ANALYZE rent.payments;
