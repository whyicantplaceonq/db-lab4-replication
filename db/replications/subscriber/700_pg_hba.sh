#!/usr/bin/env bash
# pg_hba.conf репліки (логічної): те саме правило, що на master, але без правил реплікації.
set -euo pipefail
gateway="${DB_SUBNET%.*}.1/32"
cat > "${PGDATA}/pg_hba.conf" <<HBA
# TYPE  DATABASE        USER              ADDRESS          METHOD
local   all             all                                trust
host    ${POSTGRES_DB}  ${APP_DB_USER}    ${DB_SUBNET}     scram-sha-256
host    ${POSTGRES_DB}  ${POSTGRES_USER}  ${gateway}       scram-sha-256
HBA
