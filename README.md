# TravelerAPI

Репозиторій лабораторної 4: https://github.com/whyicantplaceonq/db-lab4-replication
Лабораторна 4: реплікація PostgreSQL (логічна, фізична, синхронна, дві репліки, PgCat, безпека).
Основа: лаб. 3 (Docker) - https://github.com/whyicantplaceonq/db-lab3-docker,
лаб. 2 (k6) - https://github.com/whyicantplaceonq/db-lab2-k6-performance,
лаб. 1 (TravelerAPI) - https://github.com/whyicantplaceonq/db-lab1-traveler-api

REST API колаборативного планування подорожей: монолітний бекенд на PostgreSQL, оптимістичне блокування,
автоматичний порядок локацій, перевірка гонок.

## Стек

| Компонент | Версія / вибір |
|---|---|
| Runtime | Node.js 20+ (перевірено на 26) |
| Веб-фреймворк | Express 5 |
| Драйвер БД | `pg` 8 (пул з'єднань, параметризовані запити, без ORM) |
| СУБД | PostgreSQL 18 (Docker, `postgres:18-alpine`) master + репліки; PgCat 1.2 |
| Тести | Hurl 8 (Docker-образ або локальний), `scripts/race.mjs`, `scripts/load.mjs` |

## Запуск у Docker

```bash
cp .env.example .env            # задайте DB_PASSWORD, REPL_PASSWORD, APP_DB_PASSWORD, PGCAT_ADMIN_PASSWORD
docker compose up --build       # master (db) + логічна репліка (db_sub) + API (web), http://127.0.0.1:4567/health
```

Файли: `Dockerfile` (багатоетапна збірка, користувач `node`), `docker-compose.yml` (healthcheck, ліміти ресурсів, іменовані томи, секрети тільки з `.env`), `docker-compose.dev.yml` (режим розробки: порт БД на хості, `node --watch`), `.dockerignore`, `.env.example`.
Режим розробки: `docker compose -f docker-compose.yml -f docker-compose.dev.yml up --build`.

## Реплікація PostgreSQL (лабораторна 4)

Усе, що стосується БД, лежить у `db/`:

```
db/migrations/                     001_schema.sql, 002_app_role.sh (роль застосунку лише з DML) - виконуються і на master, і на subscriber
db/conf/                           baseline | logical | physical | sync | sync-apply .conf (+ base.conf) - режим сервера
db/replications/common/            500_orchestrate.sh - запускає міграції, потім сценарії реплікації (при першому старті тому)
db/replications/publisher/         роль реплікації, публікація tp_pub, pg_hba.conf (master)
db/replications/subscriber/        pg_hba.conf, очікування publisher, підписка tp_sub (логічна репліка)
db/replications/physical/          replica-entrypoint.sh: pg_basebackup -R і запуск postgres як standby
db/pgcat/pgcat.toml.tpl            шаблон конфігурації PgCat (паролі підставляються з оточення)
```

Режим вибирають змінні `DB_CONF` (файл `db/conf/<режим>.conf`) і `COMPOSE_PROFILES` (які репліки запускати); `scripts/mode.mjs`
перемикає режим із нуля (томи видаляються, щоб сценарії ініціалізації відпрацювали заново):

| Режим | `node scripts/mode.mjs ...` | `DB_CONF` | `COMPOSE_PROFILES` |
|---|---|---|---|
| без реплікації (еталон) | `baseline` | baseline | - |
| логічна (за замовчуванням) | `logical` | logical | logical |
| фізична, асинхронна | `physical` / `physical2` (2 репліки) | physical | physical[,replica2] |
| фізична, синхронна | `sync` / `sync2` | sync | physical[,replica2] |
| синхронна, `remote_apply` | `apply2` | sync-apply | physical,replica2 |
| PgCat перед master і 2 репліками | `pgcat` / `pgcat-sync` / `pgcat-apply` | physical / sync / sync-apply | physical,replica2,pgcat |

Перевірка й вимірювання:

```bash
node scripts/seed-demo.mjs            # тестові дані через API
node scripts/compare-db.mjs repl_db repl_replica1      # однаковість: кількість рядків і md5 таблиць
node scripts/write-bench.mjs          # вартість COMMIT (pgbench у контейнері master)
node scripts/security-check.mjs       # порти, pg_hba.conf, права ролей, негативні перевірки
node scripts/hurl.mjs 4567            # Hurl з лабораторної 1 (через API)
powershell -File scripts/perf-matrix.ps1   # серія k6 Load по режимах (див. test-results/replication-summary.md)
```

### Результати (коротко)

Повні таблиці й обмеження: [test-results/replication-summary.md](test-results/replication-summary.md), журнали перевірок: [test-results/replication/](test-results/replication/), «сирі» результати k6: `tests/performance-tests/reports/replication/`.

- Логічна, фізична й синхронна реплікація, дві репліки: дані на master і репліках збігаються (кількість рядків і md5 таблиць), Hurl 78/78 у кожному режимі.
- k6 Load (1000 VU, профіль скорочено до 1 + 3 + 1 хв): асинхронна реплікація в межах шуму не змінила p95 (≈ 4-7 мс при ≈ 355 запитів/с, лише в одного з двох запусків baseline вийшов викид 21 мс; ≈ 6-7 мс при ≈ 880 запитів/с); синхронна реплікація гірша й нестабільніша (p95 10-43 мс при ≈ 880 запитів/с, епізодичні затримки в секунди).
- PgCat: читання йдуть на репліки, але приросту швидкодії немає; Hurl через PgCat падає на застарілих читаннях (0/20 прогонів без помилок при асинхронній реплікації), 20/20 проходить лише при `remote_apply` з підтвердженням від обох реплік, ціною затримки p95 ≈ 4 с при ≈ 880 запитів/с.
- Перший (вечірній) прохід вимірювань збурений сторонніми процесами на хості й не використовується для висновків (див. звіт, розділ 2.11); у `reports/replication` каталоги без суфікса `_pN` - вечірні.

Порти опубліковані лише на `127.0.0.1`: API `4567`, master `5432`, репліки `55432` і `55433`. Підключення з хоста:
`psql -h 127.0.0.1 -p 5432 -U traveler -d traveler` (master) і `-p 55432` (репліка).

## Запуск без Docker

```bash
# PostgreSQL 16+ на порту 5433 із роллю/БД traveler; схема з db/migrations/001_schema.sql
npm install
npm start                        # API на http://127.0.0.1:4567
```

Змінні середовища: `PORT` (4567), `DATABASE_URL` (`postgres://traveler:traveler@127.0.0.1:5433/traveler`),
`PG_POOL_MAX` (20). Схема застосовується лише при першому створенні тому; щоб почати з нуля:
`docker compose down -v && docker compose up -d`.

## Тестування

```bash
npm run hurl      # tests/*.hurl (локальний hurl, або Docker-образ ghcr.io/orange-opensource/hurl)
npm run race      # проблеми 1-3 із завдання: одночасні запити до запущеного API
npm run load      # навантаження: node scripts/load.mjs [users] [seconds] [thinkMs]
```

Еквівалент із завдання: `hurl --test .\tests\ --variables-file .\tests\variables.properties`
(у `tests/variables.properties` — адреса `http://127.0.0.1:4567`).

Результати прогонів зберігаються в [test-results/](test-results/).

## Структура

```
db/              міграції, конфігурації PostgreSQL, сценарії реплікації, шаблон PgCat
docs/            travel_api_swagger.json (OpenAPI), діаграма схеми, task.md (опис завдання)
src/             app.js (маршрути, обробка помилок), validate.js, db.js, repo/ (SQL)
scripts/         race.mjs, load.mjs, hurl.mjs, mode.mjs, seed-demo.mjs, compare-db.mjs, write-bench.mjs, security-check.mjs, perf-matrix.ps1
tests/           *.hurl
test-results/    журнали прогонів
docker-compose.yml
```

## Як вирішено проблеми конкурентності

1. **Плани (проблема 1).** `UPDATE travel_plans SET …, version = version + 1 WHERE id = $1 AND version = $2`.
   Нуль змінених рядків — або план видалено (404), або версію змінили (409 з `current_version`).
2. **Порядок локацій (проблема 2).** Вставка йде в транзакції під `pg_advisory_xact_lock` плану;
   `visit_order` призначає тригер `MAX + 1`. `UNIQUE (travel_plan_id, visit_order)` лишається останнім захистом.
   Зміна `visit_order` через `PUT /api/locations/{id}` зсуває сусідів тим самим замком.
3. **Локації (проблема 3).** Спочатку `PUT /api/locations/{id}` виконував частковий `UPDATE` без версії:
   зміни різних полів не затирали одна одну лише випадково, а клієнт, що надсилає локацію цілком, перезаписував
   чужі зміни (`test-results/race-baseline-no-location-version.txt`). Далі обрано варіант **(a)** із завдання:
   `locations.version`, `PUT` вимагає `version`, `UPDATE … WHERE id = $1 AND version = $2`, збіг не знайдено — 409.
   Сусіди, яких зсунули при зміні `visit_order`, версію не змінюють — їхній вміст той самий.

## Відомі неузгодженості шаблону

- У `schema.sql` функція `assign_location_order` відкривалась `$`, а закривалась `$`; потрібен `$$` — виправлено.
- `visit_order` у діаграмі `NOT NULL`, у `schema.sql` — nullable; `UNIQUE` зроблено `DEFERRABLE`, щоб зсувати порядок.
- Swagger вказує порт 3000 і `currentVersion`, тести — порт 4567 і `current_version`; орієнтир — тести.

## Тестування продуктивності (k6, лабораторна 2)

Для baseline PostgreSQL, застосунок і k6 працюють на одному комп'ютері **без Docker**
(Docker-контейнер лише додав би накладні витрати, які оцінюються в наступній роботі).

```bash
# PostgreSQL 16 встановлений локально, порт 5432, роль/БД traveler (пароль traveler), схема з db/migrations/001_schema.sql
DATABASE_URL=postgres://traveler:traveler@127.0.0.1:5432/traveler npm start

cd tests/performance-tests
k6 run tests/smoke-test.js          # перевірка працездатності
k6 run tests/load-test.js           # Load: 1000 VU, 5m + 10m + 5m
k6 run -e THINK_SCALE=0.2 tests/stress-test.js    # Stress: сходи до 2500 VU + відновлення
k6 run -e THINK_SCALE=0.2 tests/spike-test.js     # Spike: 200 -> 3000 VU за 30 с
k6 run tests/endurance-test.js      # Endurance: 5m + 30m + 2m
```

Сценарій користувача - `tests/realistic-user-journey-test.js` (нові, досвідчені користувачі, переглядачі, з паузами).
Підсумок і таблиця «фаза -> VU -> p50/p95/p99 -> помилки» зберігаються в `tests/performance-tests/reports/`.
`scripts/sysmon.ps1` записує завантаження ЦП і пам'ять node/postgres/k6 під час тесту.
