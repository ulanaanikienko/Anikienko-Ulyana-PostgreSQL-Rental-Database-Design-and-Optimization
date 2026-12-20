-- Запуск через psql в пустой базе.
\set ON_ERROR_STOP on
\encoding UTF8
\pset pager off
SET TIME ZONE 'Europe/Moscow';
\ir sql/01_create_schema.sql
\ir sql/02_seed_data.sql
\ir sql/03_top_models_by_revenue.sql
\ir sql/04_rental_register.sql
\ir sql/05_monthly_revenue.sql
VACUUM (ANALYZE) rent.payments, rent.rental_items;
\ir sql/06_query_performance.sql
\ir sql/07_star_schema.sql
\ir sql/08_reconcile_revenue.sql
\ir sql/09_integrity_tests.sql
\ir sql/10_return_example.sql
