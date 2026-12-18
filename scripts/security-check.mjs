// Перевірка налаштувань безпеки запущеного стенда (див. розділ «Безпека» у README). Нічого не змінює.
// Використання: node scripts/security-check.mjs   (стенд має бути піднятий: node scripts/mode.mjs <режим>)
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { networkInterfaces } from 'node:os';
import net from 'node:net';

const env = Object.fromEntries(readFileSync(new URL('../.env', import.meta.url), 'utf8').split(/\r?\n/)
  .filter((l) => /^[A-Z_]+=/.test(l)).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]));
const run = (cmd, args, opts = {}) => spawnSync(cmd, args, { encoding: 'utf8', env: { ...process.env, MSYS_NO_PATHCONV: '1' }, ...opts });
const out = (r) => `${r.stdout || ''}${r.stderr || ''}`.trim();
let failed = 0;
const check = (name, ok, detail = '') => { if (!ok) failed++; console.log(`${ok ? 'OK  ' : 'FAIL'} ${name}${detail ? ' — ' + detail : ''}`); };
const head = (t) => console.log(`\n### ${t}`);

head('1. Опубліковані порти контейнерів (docker ps)');
const ps = run('docker', ['ps', '--format', '{{.Names}}\t{{.Ports}}']);
console.log(out(ps));
const published = out(ps).split('\n').flatMap((l) => l.split('\t')[1]?.split(', ') || []).filter((p) => p.includes('->'));
const exposed = published.filter((p) => !p.startsWith('127.0.0.1:'));
check('усі опубліковані порти прив’язані лише до 127.0.0.1', published.length > 0 && exposed.length === 0, exposed.join(' ; '));

head('2. Доступність портів із зовнішньої адреси хоста (не loopback)');
const lan = Object.values(networkInterfaces()).flat().find((i) => i.family === 'IPv4' && !i.internal && !i.address.startsWith('172.2'))?.address;
console.log(`адреса хоста в мережі: ${lan ? '<адреса приховано>' : 'не знайдено'}`);
const probe = (host, port) => new Promise((res) => {
  const s = net.connect({ host, port, timeout: 1500 }, () => { s.destroy(); res(true); });
  s.on('error', () => res(false)); s.on('timeout', () => { s.destroy(); res(false); });
});
for (const port of [5432, 55432, 55433, 4567]) {
  const lo = await probe('127.0.0.1', port);
  const ext = lan ? await probe(lan, port) : false;
  if (lo || ext) check(`порт ${port}: loopback ${lo ? 'відкритий' : 'закритий'}, адреса хоста в мережі ${ext ? 'ВІДКРИТИЙ' : 'недоступний'}`, !ext);
}

head('3. pg_hba.conf на master');
console.log(out(run('docker', ['exec', 'repl_db', 'sh', '-c', 'cat $PGDATA/pg_hba.conf'])));

head('4. Ролі');
console.log(out(run('docker', ['exec', 'repl_db', 'psql', '-U', env.DB_USER, '-d', env.DB_NAME, '-c',
  `select rolname, rolsuper, rolcreatedb, rolreplication, rolcanlogin from pg_roles where rolname !~ '^pg_' order by 1`])));
const app = run('docker', ['exec', 'repl_db', 'psql', '-U', env.DB_USER, '-d', env.DB_NAME, '-At', '-c', `select rolsuper from pg_roles where rolname='${env.APP_DB_USER}'`]);
check(`роль застосунку ${env.APP_DB_USER} не є суперкористувачем`, out(app) === 'f');

const net_ = out(run('docker', ['network', 'ls', '--format', '{{.Name}}'])).split('\n').find((n) => n.endsWith('_backend'));
const psql = (network, host, port, user, pass, sql, db = env.DB_NAME) => run('docker', ['run', '--rm', '--network', network, '-e', `PGPASSWORD=${pass}`, '-e', 'PGCONNECT_TIMEOUT=5',
  'postgres:18-alpine', 'psql', '-h', host, '-p', String(port), '-U', user, '-d', db, '-At', '-c', sql]);

head('5. Підключення, які мають бути дозволені');
let r = psql(net_, 'db', 5432, env.APP_DB_USER, env.APP_DB_PASSWORD, 'select current_user');
check('застосунок (роль ' + env.APP_DB_USER + ') з мережі compose', out(r) === env.APP_DB_USER, out(r));

head('6. Підключення, які мають бути заборонені');
r = psql(net_, 'db', 5432, env.DB_USER, env.DB_PASSWORD, 'select 1');
check('суперкористувач БД з контейнера в мережі compose', r.status !== 0 && /no pg_hba.conf entry/.test(out(r)), out(r).split('\n')[0]);
r = psql('bridge', 'host.docker.internal', 5432, env.APP_DB_USER, env.APP_DB_PASSWORD, 'select 1');
check('роль застосунку з контейнера в іншій мережі (через опублікований порт)', r.status !== 0 && /no pg_hba.conf entry|timeout|refused/i.test(out(r)), out(r).split('\n')[0]);
r = psql(net_, 'db', 5432, env.APP_DB_USER, 'wrong-password', 'select 1');
check('правильна роль з неправильним паролем', r.status !== 0 && /password authentication failed/.test(out(r)), out(r).split('\n')[0]);
r = psql(net_, 'db', 5432, env.REPL_USER, env.REPL_PASSWORD, 'select 1', 'postgres');
check('роль реплікації до чужої бази (postgres)', r.status !== 0 && /no pg_hba.conf entry/.test(out(r)), out(r).split('\n')[0]);

head('7. Права ролі застосунку');
r = psql(net_, 'db', 5432, env.APP_DB_USER, env.APP_DB_PASSWORD, 'create table hacked(i int)');
check('CREATE TABLE заборонено', r.status !== 0 && /permission denied/.test(out(r)), out(r).split('\n')[0]);
r = psql(net_, 'db', 5432, env.APP_DB_USER, env.APP_DB_PASSWORD, 'drop table travel_plans');
check('DROP TABLE заборонено', r.status !== 0 && /must be owner/.test(out(r)), out(r).split('\n')[0]);
r = psql(net_, 'db', 5432, env.APP_DB_USER, env.APP_DB_PASSWORD, 'select count(*) >= 0 from travel_plans');
check('SELECT у таблицях дозволено', out(r) === 't', out(r));

console.log(failed ? `\nПЕРЕВІРКА НЕ ПРОЙДЕНА: ${failed}` : '\nУСІ ПЕРЕВІРКИ ПРОЙДЕНО');
process.exit(failed ? 1 : 0);
