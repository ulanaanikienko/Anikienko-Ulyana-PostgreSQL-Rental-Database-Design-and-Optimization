BEGIN ISOLATION LEVEL REPEATABLE READ;

CREATE SCHEMA mart;

CREATE TABLE mart.dim_date (
    date_key      integer PRIMARY KEY,
    calendar_date date NOT NULL UNIQUE,
    year_no       integer NOT NULL,
    quarter_no    integer NOT NULL CHECK (quarter_no BETWEEN 1 AND 4),
    month_no      integer NOT NULL CHECK (month_no BETWEEN 1 AND 12),
    iso_weekday   integer NOT NULL CHECK (iso_weekday BETWEEN 1 AND 7),
    CHECK (year_no = EXTRACT(YEAR FROM calendar_date)
       AND quarter_no = EXTRACT(QUARTER FROM calendar_date)
       AND month_no = EXTRACT(MONTH FROM calendar_date)
       AND iso_weekday = EXTRACT(ISODOW FROM calendar_date)),
    CHECK (date_key = year_no * 10000 + month_no * 100
                    + EXTRACT(DAY FROM calendar_date)::integer)
);

CREATE TABLE mart.dim_equipment (
    equipment_key integer PRIMARY KEY,
    inventory_no  text NOT NULL UNIQUE,
    model_name    text NOT NULL,
    brand_name    text NOT NULL,
    category_name text NOT NULL
);

CREATE TABLE mart.dim_customer (
    customer_key integer PRIMARY KEY,
    full_name    text NOT NULL
);

CREATE TABLE mart.dim_employee (
    employee_key integer PRIMARY KEY,
    staff_no     text NOT NULL UNIQUE,
    full_name    text NOT NULL
);

-- Одна строка факта соответствует одному предмету в закрытом договоре.
CREATE TABLE mart.fact_rentals (
    rental_id     bigint NOT NULL,
    equipment_key integer NOT NULL REFERENCES mart.dim_equipment (equipment_key),
    date_key      integer NOT NULL REFERENCES mart.dim_date (date_key),
    customer_key  integer NOT NULL REFERENCES mart.dim_customer (customer_key),
    employee_key  integer NOT NULL REFERENCES mart.dim_employee (employee_key),
    method        text NOT NULL CHECK (method IN ('cash', 'card', 'sbp')),
    billed_days   integer NOT NULL CHECK (billed_days > 0),
    daily_rate    numeric(10, 2) NOT NULL CHECK (daily_rate > 0 AND daily_rate <> 'NaN'),
    revenue       numeric(14, 2) GENERATED ALWAYS AS (billed_days * daily_rate) STORED NOT NULL,
    PRIMARY KEY (rental_id, equipment_key)
);

CREATE PROCEDURE mart.refresh_rentals()
LANGUAGE plpgsql
AS $refresh$
BEGIN
    -- Без общего снимка блокировка защищает исходные данные от изменений.
    IF current_setting('transaction_isolation') IN ('read committed', 'read uncommitted') THEN
        LOCK TABLE rent.categories, rent.brands, rent.models, rent.equipment,
                   rent.customers, rent.employees, rent.rentals, rent.rental_items,
                   rent.payments IN SHARE MODE;
    END IF;

    TRUNCATE TABLE mart.fact_rentals, mart.dim_date, mart.dim_equipment,
                   mart.dim_customer, mart.dim_employee;

    WITH bounds AS (
        SELECT (MIN(p.paid_at) AT TIME ZONE 'Europe/Moscow')::date AS first_day,
               (MAX(p.paid_at) AT TIME ZONE 'Europe/Moscow')::date AS last_day
        FROM rent.payments AS p
        JOIN rent.rentals AS r ON r.rental_id = p.rental_id
        WHERE r.status = 'closed'
    ), days AS (
        SELECT first_day + n AS d
        FROM bounds
        CROSS JOIN LATERAL generate_series(0, last_day - first_day) AS g(n)
    )
    INSERT INTO mart.dim_date (date_key, calendar_date, year_no, quarter_no, month_no, iso_weekday)
    SELECT to_char(d, 'YYYYMMDD')::integer, d,
           EXTRACT(YEAR FROM d)::integer, EXTRACT(QUARTER FROM d)::integer,
           EXTRACT(MONTH FROM d)::integer, EXTRACT(ISODOW FROM d)::integer
    FROM days;

    -- При обновлении витрины текущие названия применяются и к прошлым выдачам.
    INSERT INTO mart.dim_equipment (equipment_key, inventory_no, model_name, brand_name, category_name)
    SELECT e.equipment_id, e.inventory_no, m.model_name, b.brand_name, c.category_name
    FROM rent.equipment AS e
    JOIN rent.models AS m ON m.model_id = e.model_id
    JOIN rent.brands AS b ON b.brand_id = m.brand_id
    JOIN rent.categories AS c ON c.category_id = m.category_id;

    INSERT INTO mart.dim_customer (customer_key, full_name)
    SELECT customer_id, full_name FROM rent.customers;

    INSERT INTO mart.dim_employee (employee_key, staff_no, full_name)
    SELECT employee_id, staff_no, full_name FROM rent.employees;

    INSERT INTO mart.fact_rentals (
        rental_id, equipment_key, date_key, customer_key, employee_key,
        method, billed_days, daily_rate
    )
    SELECT r.rental_id, i.equipment_id, d.date_key, r.customer_id, r.employee_id,
           p.method, rent.billable_days(i.issued_at, i.returned_at), i.daily_rate
    FROM rent.rentals AS r
    JOIN rent.rental_items AS i ON i.rental_id = r.rental_id
    JOIN rent.payments AS p ON p.rental_id = r.rental_id
    JOIN mart.dim_date AS d ON d.calendar_date = (p.paid_at AT TIME ZONE 'Europe/Moscow')::date
    WHERE r.status = 'closed';
END;
$refresh$;

CALL mart.refresh_rentals();
COMMIT;
