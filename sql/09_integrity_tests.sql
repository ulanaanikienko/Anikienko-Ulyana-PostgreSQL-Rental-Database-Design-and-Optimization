BEGIN;
SET CONSTRAINTS ALL DEFERRED;

DO $tests$
DECLARE
    item_a     CONSTANT integer := 1000000001;
    item_b     CONSTANT integer := 1000000002;
    finished   CONSTANT bigint  := 1000000001;
    ongoing    CONSTANT bigint  := 1000000002;
    cancelled  CONSTANT bigint  := 1000000003;
    t0         CONSTANT timestamptz := TIMESTAMPTZ '2026-05-01 10:00:00+03';
    return_a   CONSTANT timestamptz := t0 + interval '24 hours';
    return_b   CONSTANT timestamptz := t0 + interval '25 hours 1 second';
BEGIN
    IF rent.billable_days(t0, return_a) IS DISTINCT FROM 1
       OR rent.billable_days(t0 + interval '1 hour', return_b) IS DISTINCT FROM 2
       OR rent.billable_days(t0, NULL) IS NOT NULL THEN
        RAISE EXCEPTION 'Ошибка расчета оплачиваемых суток';
    END IF;

    INSERT INTO rent.equipment (equipment_id, model_id, inventory_no)
    VALUES (item_a, 1, 'TEST-001'), (item_b, 1, 'TEST-002');

    INSERT INTO rent.rentals (rental_id, customer_id, employee_id, created_at, status)
    VALUES (finished,  1, 1, t0,                        'closed'),
           (ongoing,   1, 1, t0 + interval '23 hours', 'active'),
           (cancelled, 1, 1, t0,                        'cancelled');

    -- Повторная выдача в момент возврата разрешена.
    INSERT INTO rent.rental_items
        (rental_id, equipment_id, issued_at, due_at, returned_at, daily_rate)
    VALUES
        (finished, item_a, t0, return_a, return_a, 100.00),
        (finished, item_b, t0 + interval '1 hour', t0 + interval '25 hours', return_b, 150.00),
        (ongoing,  item_a, return_a, return_a + interval '24 hours', NULL, 100.00);

    INSERT INTO rent.payments (payment_id, rental_id, paid_at, method, amount)
    VALUES (1000000001, finished, return_b, 'card', 400.00);
    SET CONSTRAINTS ALL IMMEDIATE;
    SET CONSTRAINTS ALL DEFERRED;

    BEGIN
        UPDATE rent.equipment SET inventory_no = 'TEST-001' WHERE equipment_id = item_b;
        RAISE EXCEPTION 'Принят повтор инвентарного номера';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;
    BEGIN
        UPDATE rent.rentals SET customer_id = NULL WHERE rental_id = ongoing;
        RAISE EXCEPTION 'Принят договор без клиента';
    EXCEPTION WHEN not_null_violation THEN NULL;
    END;
    BEGIN
        UPDATE rent.rentals SET employee_id = 1000000003 WHERE rental_id = ongoing;
        RAISE EXCEPTION 'Принята ссылка на несуществующего сотрудника';
    EXCEPTION WHEN foreign_key_violation THEN NULL;
    END;
    BEGIN
        UPDATE rent.rental_items SET daily_rate = 0 WHERE rental_id = ongoing;
        RAISE EXCEPTION 'Принят нулевой тариф';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE rent.rental_items SET due_at = issued_at WHERE rental_id = ongoing;
        RAISE EXCEPTION 'Принят нулевой плановый срок аренды';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE rent.rental_items SET returned_at = issued_at WHERE rental_id = ongoing;
        RAISE EXCEPTION 'Принят возврат в момент выдачи';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO rent.payments (payment_id, rental_id, paid_at, method, amount)
        VALUES (1000000002, finished, return_b, 'cash', 400.00);
        RAISE EXCEPTION 'Принята повторная оплата';
    EXCEPTION WHEN unique_violation THEN NULL;
    END;

    BEGIN
        UPDATE rent.rental_items SET issued_at = return_a - interval '1 second'
        WHERE rental_id = ongoing;
        RAISE EXCEPTION 'Допущено пересечение выдач на секунду';
    EXCEPTION WHEN exclusion_violation THEN NULL;
    END;
    BEGIN
        INSERT INTO rent.rentals (rental_id, customer_id, employee_id, created_at, status)
        VALUES (1000000004, 1, 1, t0 + interval '72 hours', 'active');
        INSERT INTO rent.rental_items (rental_id, equipment_id, issued_at, due_at, daily_rate)
        VALUES (1000000004, item_a, t0 + interval '72 hours', t0 + interval '96 hours', 100.00);
        RAISE EXCEPTION 'Повторно выдан невозвращенный предмет';
    EXCEPTION WHEN exclusion_violation THEN NULL;
    END;

    -- Отложенные ограничения должны сработать внутри тестового блока.
    BEGIN
        UPDATE rent.rentals SET created_at = t0 + interval '1 second'
        WHERE rental_id = finished;
        SET CONSTRAINTS ALL IMMEDIATE;
        RAISE EXCEPTION 'Разрешена выдача до оформления договора';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE rent.payments SET amount = 399.99 WHERE rental_id = finished;
        SET CONSTRAINTS ALL IMMEDIATE;
        RAISE EXCEPTION 'Принята недоплата в одну копейку';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE rent.payments SET paid_at = return_b - interval '1 second'
        WHERE rental_id = finished;
        SET CONSTRAINTS ALL IMMEDIATE;
        RAISE EXCEPTION 'Принята оплата до последнего возврата';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        DELETE FROM rent.payments WHERE rental_id = finished;
        SET CONSTRAINTS ALL IMMEDIATE;
        RAISE EXCEPTION 'Закрытый договор остался без оплаты';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE rent.rental_items SET returned_at = due_at WHERE rental_id = ongoing;
        SET CONSTRAINTS ALL IMMEDIATE;
        RAISE EXCEPTION 'Договор остался активным после возврата всех предметов';
    EXCEPTION WHEN check_violation THEN NULL;
    END;
    BEGIN
        UPDATE rent.rentals SET status = 'cancelled' WHERE rental_id = ongoing;
        SET CONSTRAINTS ALL IMMEDIATE;
        RAISE EXCEPTION 'Отменен договор с выданным предметом';
    EXCEPTION WHEN check_violation THEN NULL;
    END;

    SET CONSTRAINTS ALL IMMEDIATE;
    RAISE NOTICE 'Тарификация и стык интервалов проверены. Все 15 нарушений отклонены.';
END;
$tests$;

ROLLBACK;
