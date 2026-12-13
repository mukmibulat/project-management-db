# Сервис управления проектами (База данных)

Учебный проект по дисциплине **«Базы данных»** — проектирование и реализация реляционной базы данных для сервиса управления проектами, задачами, участниками и учётом рабочего времени.

**СУБД:** PostgreSQL

---

## Что сделано на данный момент

1. **Описание предметной области и бизнес-логики** ([`docs/description-01.pdf`](docs/description-01.pdf))
   - Определены назначение системы, роли (`Администратор`, `owner`, `manager`, `member`), 8 основных сущностей, 5 бизнес-процессов, 12 бизнес-правил, ограничения целостности и границы системы.
2. **Концептуальная и логическая модели, нормализация до 3НФ** ([`docs/database_design-02.pdf`](docs/database_design-02.pdf))
   - Построена ER-диаграмма в нотации «вороньей лапки» (связи `M:N` раскрыты через `project_members` и `task_labels`).
   - Описаны логическая схема, функциональные зависимости, соответствие 1НФ–3НФ и пример декомпозиции.
3. **Физическая модель** ([`sql/schema.sql`](sql/schema.sql))
   - Восемь основных таблиц (`users`, `projects`, `project_members`, `tasks`, `comments`, `time_entries`, `labels`, `task_labels`) связаны с помощью `PRIMARY KEY`, `FOREIGN KEY` (`ON DELETE CASCADE` / `RESTRICT`). Для создателя и исполнителя задачи используются составные внешние ключи на `project_members`.
   - Роли, статусы и приоритеты проверяются через `CHECK`. После выполнения `schema.sql` в базе 8 таблиц. Для раздела 7 скрипт `triggers.sql` отдельно создаёт девятую таблицу `task_status_history` для журнала аудита.
4. **Наполнение тестовыми данными** ([`sql/data.sql`](sql/data.sql))
   - В 8 таблиц загружаются 550 записей. В наборе 30 пользователей, 10 проектов, 50 записей об участии в проектах, 50 задач, 150 комментариев, 150 записей учёта времени, 10 меток и 100 связей задач с метками.
5. **SQL-запросы** ([`sql/queries.sql`](sql/queries.sql), отчёт [`docs/docx_format/queries-05.docx`](docs/docx_format/queries-05.docx))
   - Подготовлены 16 запросов (17 операторов, включая представление `v_task_overview`): простая выборка, `INNER JOIN` (3+ таблиц), `LEFT JOIN`, `GROUP BY` + `HAVING`, скалярные подзапросы, `IN`, `EXISTS`/`NOT EXISTS`, `CTE` (`WITH`), оконные функции (`ROW_NUMBER`, `RANK`, `SUM() OVER`), операции над множествами (`EXCEPT`, `UNION ALL`), выражения `CASE`, работа с датами и строками, а также `CREATE VIEW`.
   - В DBeaver выделяйте запрос целиком, включая обе части `EXCEPT` в №13 или все три части `UNION ALL` в №16. В №14 разница в днях зависит от даты запуска.
6. **Функции** ([`sql/functions.sql`](sql/functions.sql), [отчёт](docs/docx_format/functions-06.docx))
   - Расчёт длительности задачи, отчёт за период и запись рабочего времени.
7. **Триггеры** ([`sql/triggers.sql`](sql/triggers.sql), [проверки](sql/tests.sql))
   - Шесть триггеров проверяют владельца проекта, права создателя задачи, участие в проекте при комментировании и учёте времени, а также ведут журнал статусов. Проект и его владельца нужно добавлять в одной транзакции.

---

## Структура репозитория

```text
project-management-db/
├── README.md
├── docs/
│   ├── description-01.pdf
│   ├── database_design-02.pdf
│   ├── queries-05.pdf
│   ├── functions-06.pdf
│   ├── project-management.pdf
│   └── docx_format/
│       ├── description-01.docx
│       ├── database_design-02.docx
│       ├── queries-05.docx
│       └── functions-06.docx
└── sql/
    ├── schema.sql
    ├── data.sql
    ├── queries.sql
    ├── functions.sql
    ├── triggers.sql
    └── tests.sql
```

---

## Порядок запуска (PostgreSQL)

Скрипты рассчитаны на последовательный запуск на чистой базе данных:

1. Создать базу данных (например, `project_management_db`):
   ```sql
   create database project_management_db;
   ```
2. Выполнить скрипты по очереди через `psql` (или в DBeaver через **Выполнить SQL-скрипт**):
   ```bash
   psql -U postgres -d project_management_db -f sql/schema.sql
   psql -U postgres -d project_management_db -f sql/data.sql
   psql -U postgres -d project_management_db -f sql/queries.sql
   psql -U postgres -d project_management_db -f sql/functions.sql
   ```
3. Для проверки триггеров и аудита выполните ещё два скрипта. В результате в базе будет 8 основных таблиц и журнал.
   ```bash
   psql -U postgres -d project_management_db -f sql/triggers.sql
   psql -U postgres -d project_management_db -f sql/tests.sql
   ```
   После запуска `tests.sql` тестовые изменения откатываются.
4. Чтобы повторить результаты запросов из отчёта, выполните `queries.sql` до вызова `log_task_time`. Эта функция добавляет запись времени и переводит новую задачу в работу. Для демонстрации без сохранения изменений выполните пример в транзакции.
   ```sql
   begin;
   select log_task_time(3, 23, date '2025-11-20', 2.50, 'Настройка ролевой модели');
   select task_id, status from tasks where task_id = 3;
   select task_id, old_status, new_status from task_status_history where task_id = 3;
   rollback;
   ```
