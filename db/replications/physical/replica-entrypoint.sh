#!/bin/sh
# Точка входу фізичної репліки: при першому старті робить pg_basebackup з master, далі запускає postgres як standby.
# DDL переносити не потрібно: копіюється весь кластер (схема, ролі, pg_hba.conf).
set -eu

PGDATA="${PGDATA:-/var/lib/postgresql/18/docker}"

if [ ! -s "$PGDATA/PG_VERSION" ]; then
  echo "[replica] чекаю на master (db:5432)..."
  until pg_isready -h db -p 5432 -U repuser -d traveler >/dev/null 2>&1; do sleep 2; done
  mkdir -p "$PGDATA" && chmod 700 "$PGDATA"
  echo "[replica] pg_basebackup з master, слот ${REPLICA_NAME}_slot"
  PGPASSWORD=rep_pass pg_basebackup -h db -p 5432 -U repuser -D "$PGDATA" \
    -X stream -R -C -S "${REPLICA_NAME}_slot" --checkpoint=fast
  # -R створив standby.signal і primary_conninfo у postgresql.auto.conf
fi

exec postgres -c "config_file=/etc/postgresql/${DB_CONF:-physical}.conf" -c "cluster_name=${REPLICA_NAME}"
