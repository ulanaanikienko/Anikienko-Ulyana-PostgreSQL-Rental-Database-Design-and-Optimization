-- При запуске вручную сначала выполните эту команду вне транзакции.
-- VACUUM (ANALYZE) rent.payments, rent.rental_items;
BEGIN;
SET LOCAL TIME ZONE 'Europe/Moscow';
DROP INDEX IF EXISTS rent.ix_payments_paid_at;
DROP INDEX IF EXISTS rent.ix_items_cover;

CREATE TEMP TABLE baseline ON COMMIT DROP AS
SELECT * FROM rent.top_models(DATE '2026-11-28');

CREATE TEMP TABLE runs (
    stage integer,
    run_no integer,
    execution_ms numeric,
    shared_hits bigint,
    shared_reads bigint
) ON COMMIT DROP;

-- Первый запуск нужен для прогрева, следующие семь — для замеров.
CREATE FUNCTION pg_temp.measure(p_stage integer) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    plan_json json;
BEGIN
    FOR n IN 0..7 LOOP
        EXECUTE $q$EXPLAIN (ANALYZE, BUFFERS, FORMAT JSON)
            SELECT * FROM rent.top_models(DATE '2026-11-28')$q$
        INTO plan_json;
        IF n > 0 THEN
            INSERT INTO runs VALUES (
                p_stage, n,
                (plan_json->0->>'Execution Time')::numeric,
                (plan_json->0->'Plan'->>'Shared Hit Blocks')::bigint,
                (plan_json->0->'Plan'->>'Shared Read Blocks')::bigint
            );
        END IF;
    END LOOP;
END;
$$;

SELECT pg_temp.measure(0);
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM rent.top_models(DATE '2026-11-28');

CREATE INDEX ix_payments_paid_at ON rent.payments (paid_at) INCLUDE (rental_id);
SELECT pg_temp.measure(1);
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM rent.top_models(DATE '2026-11-28');

CREATE INDEX ix_items_cover ON rent.rental_items (rental_id)
    INCLUDE (equipment_id, issued_at, returned_at, daily_rate);
SELECT pg_temp.measure(2);
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM rent.top_models(DATE '2026-11-28');

DO $check$
BEGIN
    IF EXISTS (
        (TABLE baseline EXCEPT ALL SELECT * FROM rent.top_models(DATE '2026-11-28'))
        UNION ALL
        (SELECT * FROM rent.top_models(DATE '2026-11-28') EXCEPT ALL TABLE baseline)
    ) THEN
        RAISE EXCEPTION 'Итоговый набор строк изменился';
    END IF;
END;
$check$;

SELECT * FROM runs ORDER BY stage, run_no;
SELECT stage, percentile_disc(0.5) WITHIN GROUP (ORDER BY execution_ms) AS median_ms,
       min(execution_ms) AS min_ms, max(execution_ms) AS max_ms,
       percentile_disc(0.5) WITHIN GROUP (ORDER BY shared_hits) AS median_hits,
       percentile_disc(0.5) WITHIN GROUP (ORDER BY shared_reads) AS median_reads
FROM runs GROUP BY stage ORDER BY stage;

SELECT indexrelname AS index_name, pg_relation_size(indexrelid) AS size_bytes
FROM pg_stat_user_indexes
WHERE schemaname = 'rent' AND indexrelname IN ('ix_payments_paid_at', 'ix_items_cover')
ORDER BY indexrelname;
DROP FUNCTION pg_temp.measure(integer);
COMMIT;
