# PgCat: пул з'єднань + розділення читання/запису. Шаблон: @ІМЕНА@ підставляються з оточення при старті
# контейнера (див. entrypoint у docker-compose.yml), тому паролів у git немає.

[general]
host = "0.0.0.0"
port = 6432
enable_prometheus_exporter = false
connect_timeout = 5000
idle_timeout = 30000
# сервер, що не відповів на healthcheck, на 60 с виключається з балансування
healthcheck_timeout = 1000
healthcheck_delay = 30000
ban_time = 60
worker_threads = 4
# prepared statements клієнтів кешуються в пулі (потрібно для transaction-режиму з драйвером pg)
prepared_statements = true
prepared_statements_cache_size = 500
admin_username = "pgcat_admin"
admin_password = "@PGCAT_ADMIN_PASSWORD@"

[pools.@DB_NAME@]
# transaction: серверне з'єднання повертається в пул після кожної транзакції
pool_mode = "transaction"
# запити читання (SELECT) розбираються парсером і йдуть на репліки, усе інше (INSERT/UPDATE/DELETE/DDL, транзакції) – на master
load_balancing_mode = "random"
default_role = "any"
query_parser_enabled = true
query_parser_read_write_splitting = true
# false: master не бере читання, поки є живі репліки
primary_reads_enabled = false
sharding_function = "pg_bigint_hash"

[pools.@DB_NAME@.users.0]
username = "@APP_DB_USER@"
password = "@APP_DB_PASSWORD@"
pool_size = 40
statement_timeout = 0

[pools.@DB_NAME@.shards.0]
servers = [
  ["db", 5432, "primary"],
  ["replica1", 5432, "replica"],
  ["replica2", 5432, "replica"],
]
database = "@DB_NAME@"
