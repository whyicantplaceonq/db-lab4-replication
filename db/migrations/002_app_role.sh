#!/usr/bin/env bash
# Роль застосунку з мінімальними правами (лише DML у таблицях схеми public): не суперкористувач, без DDL.
# Пароль береться зі змінної оточення APP_DB_PASSWORD. Ролі не реплікуються логічною реплікацією,
# тому цей сценарій (як і весь каталог міграцій) виконується і на master, і на subscriber.
set -euo pipefail
psql -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$POSTGRES_DB" <<'SQL'
\getenv appuser APP_DB_USER
\getenv apppass APP_DB_PASSWORD
\getenv dbname POSTGRES_DB

CREATE ROLE :"appuser" WITH LOGIN PASSWORD :'apppass' NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION;
GRANT CONNECT ON DATABASE :"dbname" TO :"appuser";
GRANT USAGE ON SCHEMA public TO :"appuser";
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO :"appuser";
SQL
