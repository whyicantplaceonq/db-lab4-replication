// Мікротест запису без застосунку: pgbench усередині контейнера master вставляє рядки в travel_plans
// (кожен INSERT = окрема транзакція = один COMMIT). Показує вартість реплікації для COMMIT:
// затримка однієї транзакції (1 клієнт) і пропускна здатність (16 клієнтів).
// Використання: node scripts/write-bench.mjs [секунд, за замовч. 10]   (стенд має бути піднятий: node scripts/mode.mjs <режим>)
import { spawnSync } from 'node:child_process';

const secs = process.argv[2] || '10';
const sh = (cmd) => spawnSync('docker', ['exec', '-e', 'PGOPTIONS=', 'repl_db', 'sh', '-c', cmd], { encoding: 'utf8' });
const psql = (sql) => `psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -qAt -c "${sql}"`;

const mode = sh(psql("select current_setting('synchronous_commit') || ' / sync_names=' || coalesce(nullif(current_setting('synchronous_standby_names'), ''), '-') || ' / wal_level=' || current_setting('wal_level') || ' / standbys=' || (select count(*) from pg_stat_replication)")).stdout.trim();
console.log(`Налаштування master: ${mode}`);
sh(psql('truncate travel_plans cascade'));
sh(`echo "INSERT INTO travel_plans (title, currency) VALUES ('bench', 'USD');" > /tmp/w.sql`);
for (const clients of [1, 16]) {
  const r = sh(`pgbench -n -h /var/run/postgresql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c ${clients} -j ${Math.min(clients, 4)} -T ${secs} -f /tmp/w.sql`);
  const o = r.stdout + r.stderr;
  const lat = /latency average = ([\d.]+) ms/.exec(o)?.[1];
  const tps = /tps = ([\d.]+)/.exec(o)?.[1];
  console.log(`клієнтів ${String(clients).padStart(2)}: ${tps} транзакцій/с, середня затримка COMMIT ${lat} мс`);
}
sh(psql('truncate travel_plans cascade'));
