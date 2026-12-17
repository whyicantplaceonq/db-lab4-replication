// Перемикає режим реплікації з нуля (томи видаляються: сценарії ініціалізації мають відпрацювати заново).
// Використання: node scripts/mode.mjs <baseline|logical|physical|sync|physical2|sync2> [--keep]
//   baseline  - тільки master, без реплікації            (DB_CONF=baseline)
//   logical   - master + логічна репліка                 (DB_CONF=logical, профіль logical)
//   physical  - master + 1 фізична репліка, асинхронно    (DB_CONF=physical, профіль physical)
//   sync      - те саме, але синхронна реплікація        (DB_CONF=sync, профіль physical)
//   physical2 / sync2 - дві фізичні репліки              (профілі physical,replica2)
import { spawnSync } from 'node:child_process';

const modes = {
  baseline: { DB_CONF: 'baseline', COMPOSE_PROFILES: '' },
  logical: { DB_CONF: 'logical', COMPOSE_PROFILES: 'logical' },
  physical: { DB_CONF: 'physical', COMPOSE_PROFILES: 'physical' },
  sync: { DB_CONF: 'sync', COMPOSE_PROFILES: 'physical' },
  physical2: { DB_CONF: 'physical', COMPOSE_PROFILES: 'physical,replica2' },
  sync2: { DB_CONF: 'sync', COMPOSE_PROFILES: 'physical,replica2' },
};
const mode = process.argv[2];
if (!modes[mode]) { console.error('Режими: ' + Object.keys(modes).join(', ')); process.exit(2); }
const env = { ...process.env, ...modes[mode] };
const run = (args) => { const r = spawnSync('docker', ['compose', ...args], { stdio: 'inherit', env }); if (r.status) process.exit(r.status); };
// у down мають бути ті самі профілі, інакше контейнери інших режимів лишаться
run(['--profile', '*', 'down', ...(process.argv.includes('--keep') ? [] : ['-v'])]);
run(['up', '-d', '--build', '--wait']);
console.log(`Режим ${mode}: DB_CONF=${env.DB_CONF} COMPOSE_PROFILES=${env.COMPOSE_PROFILES || '(без профілів)'}`);
