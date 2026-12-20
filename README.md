# Пункт проката спортивного инвентаря

**Аникиенко Ульяна Георгиевна**

Итоговое домашнее задание по дисциплине «Базы данных»

[Открыть проект и инструкцию по запуску](https://github.com/ulanaanikienko/Anikienko-Ulyana-PostgreSQL-Rental-Database-Design-and-Optimization/tree/rental-project) · [Отчет в Word](https://github.com/ulanaanikienko/Anikienko-Ulyana-PostgreSQL-Rental-Database-Design-and-Optimization/blob/rental-project/docs/Отчет_Аникиенко_УГ.docx) · [Скачать проект целиком](https://github.com/ulanaanikienko/Anikienko-Ulyana-PostgreSQL-Rental-Database-Design-and-Optimization/archive/refs/heads/rental-project.zip)

База данных PostgreSQL хранит сведения о клиентах, инвентаре, выдачах, возвратах и платежах. Один договор может включать несколько предметов с разными сроками возврата. База проверяет периоды проката и сумму оплаты по каждому договору.

## Материалы для проверки

| Раздел | Файлы |
|---|---|
| Структура базы и нормализация | [ER-диаграмма](https://github.com/ulanaanikienko/Anikienko-Ulyana-PostgreSQL-Rental-Database-Design-and-Optimization/blob/rental-project/diagrams/rental_erd.png) и [описание модели](https://github.com/ulanaanikienko/Anikienko-Ulyana-PostgreSQL-Rental-Database-Design-and-Optimization/blob/rental-project/docs/data_model.md) |
| Реализация и аналитические запросы | [SQL-скрипты](https://github.com/ulanaanikienko/Anikienko-Ulyana-PostgreSQL-Rental-Database-Design-and-Optimization/tree/rental-project/sql) и [запуск через psql](https://github.com/ulanaanikienko/Anikienko-Ulyana-PostgreSQL-Rental-Database-Design-and-Optimization/blob/rental-project/run_all.sql) |
| Проверка и оптимизация | [Результаты запросов, тесты и планы выполнения](https://github.com/ulanaanikienko/Anikienko-Ulyana-PostgreSQL-Rental-Database-Design-and-Optimization/tree/rental-project/results) |
| Аналитическая витрина | [Схема «звезда»](https://github.com/ulanaanikienko/Anikienko-Ulyana-PostgreSQL-Rental-Database-Design-and-Optimization/blob/rental-project/diagrams/star_schema.png) |

Все материалы находятся в ветке `rental-project`. Для проверки использованы учебные данные за июнь – ноябрь 2026 года.
