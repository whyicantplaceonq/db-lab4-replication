// Порівнює вміст master і реплік: кількість рядків та контрольна сума кожної таблиці.
// Використання: node scripts/compare-db.mjs [контейнер ...]   (за замовч.: repl_db repl_replica)
import { spawnSync } from 'node:child_process';

const containers = process.argv.length > 2 ? process.argv.slice(2) : ['repl_db', 'repl_replica'];
const sql = `select 'travel_plans', count(*), coalesce(md5(string_agg(t::text, '|' order by id)), '-') from travel_plans t
union all select 'locations', count(*), coalesce(md5(string_agg(l::text, '|' order by id)), '-') from locations l`;
const rows = containers.map((c) => {
  const r = spawnSync('docker', ['exec', c, 'sh', '-c', `psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -At -F ' ' -c "${sql.replace(/\n/g, ' ')}"`], { encoding: 'utf8' });
  if (r.status !== 0) throw new Error(`${c}: ${r.stderr}`);
  return [c, r.stdout.trim().split('\n').map((l) => l.split(' '))];
});
let same = true;
for (const [c, tables] of rows) {
  console.log(c.padEnd(14), tables.map(([t, n, h]) => `${t}: ${n} рядків, md5 ${h}`).join(' | '));
  if (JSON.stringify(tables) !== JSON.stringify(rows[0][1])) same = false;
}
console.log(same ? 'ОДНАКОВО: усі вузли містять ті самі дані' : 'РІЗНІ: дані вузлів відрізняються');
process.exit(same ? 0 : 1);
