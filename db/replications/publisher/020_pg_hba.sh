#!/usr/bin/env bash
set -euo pipefail
# Дозволити subscriber (логічна) підключатися по паролю до всіх баз під користувачем repuser,
# а фізичній репліці (pg_basebackup, потокова реплікація) – до спеціального «бази» replication
echo "host all repuser 0.0.0.0/0 md5" >> "${PGDATA}/pg_hba.conf"
echo "host replication repuser 0.0.0.0/0 md5" >> "${PGDATA}/pg_hba.conf"
