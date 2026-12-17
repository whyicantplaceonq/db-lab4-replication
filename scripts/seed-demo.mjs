// Створює через API кілька планів і локацій, змінює й видаляє частину з них —
// щоб було що порівнювати на master і репліках. Використання: node scripts/seed-demo.mjs [порт]
const base = `http://127.0.0.1:${process.argv[2] || 4567}/api`;
const call = async (method, path, body) => {
  const r = await fetch(base + path, { method, headers: { 'Content-Type': 'application/json' }, body: body ? JSON.stringify(body) : undefined });
  const text = await r.text();
  if (!r.ok) throw new Error(`${method} ${path} -> ${r.status} ${text}`);
  return text ? JSON.parse(text) : null;
};

const cities = [['Paris', 48.8566, 2.3522], ['Rome', 41.9028, 12.4964], ['Vienna', 48.2082, 16.3738], ['Prague', 50.0755, 14.4378]];
const plans = [];
for (let i = 1; i <= 5; i++) {
  const p = await call('POST', '/travel-plans', { title: `Demo trip ${i}`, description: 'replication demo', start_date: '2026-06-01', end_date: '2026-06-10', budget: 1000 * i, currency: 'EUR', is_public: i % 2 === 0 });
  for (const [name, lat, lon] of cities.slice(0, 2 + (i % 3))) {
    await call('POST', `/travel-plans/${p.id}/locations`, { name, latitude: lat, longitude: lon, budget: 100 });
  }
  plans.push(p);
}
// оновлення плану та локації (optimistic locking), видалення
const full = await call('GET', `/travel-plans/${plans[0].id}`);
await call('PUT', `/travel-plans/${plans[0].id}`, { title: 'Demo trip 1 (updated)', version: full.version });
const loc = full.locations[0];
await call('PUT', `/locations/${loc.id}`, { name: `${loc.name} (updated)`, version: loc.version });
await call('DELETE', `/travel-plans/${plans[4].id}`);
console.log('seeded: plans created 5, one updated, one location updated, one plan deleted');
