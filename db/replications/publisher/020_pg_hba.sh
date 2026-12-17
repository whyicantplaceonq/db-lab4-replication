#!/usr/bin/env bash
# Мінімальний pg_hba.conf замість стандартного образу (там «host all all all scram-sha-256» – з будь-якої адреси).
# Дозволено лише підмережу compose-мережі (DB_SUBNET) і лише потрібним ролям; адміністратор БД – тільки з шлюзу
# мережі (це підключення з хоста через опублікований порт 127.0.0.1) і через локальний сокет усередині контейнера.
set -euo pipefail
gateway="${DB_SUBNET%.*}.1/32"
cat > "${PGDATA}/pg_hba.conf" <<HBA
# TYPE  DATABASE        USER              ADDRESS          METHOD
local   all             all                                trust
host    ${POSTGRES_DB}  ${APP_DB_USER}    ${DB_SUBNET}     scram-sha-256
host    ${POSTGRES_DB}  ${POSTGRES_USER}  ${gateway}       scram-sha-256
host    ${POSTGRES_DB}  ${REPL_USER}      ${DB_SUBNET}     scram-sha-256
host    replication     ${REPL_USER}      ${DB_SUBNET}     scram-sha-256
HBA
