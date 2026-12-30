import assert from 'node:assert/strict';
import { after, before, beforeEach, test } from 'node:test';

import express from 'express';

import { createApi } from '../src/api.js';
import { Store } from '../src/store.js';
import { FakeDb } from './fake_db.js';

let now, db, api, server, base;

before(async () => {
  const app = express();
  app.use((req, res, next) => api(req, res, next));
  await new Promise((r) => (server = app.listen(0, r)));
  base = `http://127.0.0.1:${server.address().port}`;
});

// A fresh database and API for each test, so nothing is shared between them.
beforeEach(() => {
  now = Date.parse('2026-12-31T12:00:00+08:00');
  db = new FakeDb(() => now);
  db.data.food_stalls.set('s1', {
    stallName: 'Kafe Contoh', latitude: 3.07, longitude: 101.5, priceRange: 'RM 5-10', crowdLevel: 'low',
  });
  api = createApi({
    store: new Store(db),
    clock: () => now,
    verifyToken: async (t) => {
      if (t === 'bad') throw new Error('invalid');
      return { uid: t, name: `Name ${t}` };
    },
  });
});
after(() => server.close());

async function call(path, { user = 'u1', body } = {}) {
  const res = await fetch(base + path, {
    method: body === undefined ? 'GET' : 'POST',
    headers: { ...(user && { authorization: `Bearer ${user}` }), 'content-type': 'application/json' },
    body: typeof body === 'string' ? body : body && JSON.stringify(body),
  });
  return { status: res.status, headers: res.headers, json: await res.json() };
}
const send = (user, crowdLevel = 'high', stallId = 's1') =>
  call('/api/crowd-reports', { user, body: { stallId, crowdLevel, note: ' long queue ' } });

test('health is public, the API needs a valid token', async () => {
  assert.equal((await call('/health', { user: null })).status, 200);
  assert.equal((await call('/api/stalls/s1/wait-time', { user: null })).status, 401);
  assert.equal((await call('/api/stalls/s1/wait-time', { user: 'bad' })).status, 401);
});

test('third person changes the crowd status', async () => {
  const first = await send('u1');
  assert.equal(first.status, 201);
  assert.deepEqual([first.json.crowdLevel, first.json.votes, first.json.votesNeeded], ['low', 1, 3]);
  await send('u2');
  assert.equal((await send('u3')).json.crowdLevel, 'high');
  assert.equal(db.data.food_stalls.get('s1').crowdLevel, 'high');
  assert.equal(db.data.food_stalls.get('s1').stallName, 'Kafe Contoh');
  const { timestamp, ...saved } = db.data.crowd_reports.get(first.json.reportId);
  assert.deepEqual(saved, {
    reportId: first.json.reportId, userId: 'u1', userName: 'Name u1', stallId: 's1',
    stallName: 'Kafe Contoh', crowdLevel: 'high', crowdScore: 3, note: 'long queue',
  });
});

test('same person must wait ten minutes', async () => {
  await send('u1');
  now += 4 * 60000;
  const again = await send('u1', 'low');
  assert.equal(again.status, 429);
  assert.equal(again.headers.get('retry-after'), '360');
  assert.match(again.json.error.message, /6 minutes/);
  now += 6 * 60000;
  assert.equal((await send('u1', 'low')).status, 201);
});

test('bad input is rejected', async () => {
  assert.equal((await send('u1', 'packed')).status, 400);
  assert.equal((await send('u1', 'toString')).status, 400);
  assert.equal((await send('u1', 'high', 'a/b')).status, 400);
  assert.equal((await send('u1', 'high', 'nope')).status, 404);
  assert.equal((await call('/api/crowd-reports', { body: '{oops' })).status, 400);
  assert.equal((await call('/api/crowd-reports', { body: '' })).status, 400);
  assert.equal((await call('/api/stalls/recommendations?lat=3')).status, 400);
  assert.equal((await call('/api/stalls/recommendations?lat=abc&lng=1')).status, 400);
  assert.equal((await call('/api/nothing')).status, 404);
  assert.equal(db.data.crowd_reports.size, 0);
});

test('waiting time follows the reports', async () => {
  const url = '/api/stalls/s1/wait-time';
  assert.equal((await call(url)).json.available, false);
  await send('u1', 'moderate');
  assert.deepEqual((await call(url)).json, {
    stallId: 's1', available: true, estimatedWaitMinutes: 12, reportsUsed: 1, confidence: 'low',
  });
  now += 3 * 3600000;
  assert.equal((await call(url)).json.available, false);
  assert.equal((await call('/api/stalls/nope/wait-time')).status, 404);
});

test('recommendations return ranked stalls', async () => {
  await send('u1', 'low');
  const { status, json } = await call('/api/stalls/recommendations?lat=3.07&lng=101.5&maxPrice=10');
  assert.equal(status, 200);
  assert.equal(json.count, 1);
  assert.equal(json.results[0].estimatedWaitMinutes, 4);
  assert.deepEqual(json.results[0].reasons, ['Near you', 'Low crowd now', 'Budget friendly']);
});

test('old opening hours of a Google copy are not trusted', async () => {
  db.data.food_stalls.set('g', {
    stallName: 'Google Kafe', latitude: 3.07, longitude: 101.5, operatingHours: 'Closed', isFromGoogleAPI: true,
  });
  db.data.food_stalls.set('c', { stallName: 'Tutup', latitude: 3.07, longitude: 101.5, operatingHours: 'Closed' });
  const { json } = await call('/api/stalls/recommendations?lat=3.07&lng=101.5');
  assert.deepEqual(json.results.map((s) => s.id).sort(), ['g', 's1']);
});

test('a server fault hides its details', async (t) => {
  t.mock.method(console, 'error', () => {});
  db.collection = () => { throw new Error('secret detail'); };
  const r = await call('/api/stalls/s1/wait-time');
  assert.equal(r.status, 500);
  assert.doesNotMatch(JSON.stringify(r.json), /secret/);
});

test('recommendations include the live stalls the app sends', async () => {
  const google = {
    id: 'ChIJnew', stallName: 'Google Cafe', latitude: 3.0701, longitude: 101.5,
    priceRange: 'RM 1-20', operatingHours: '5:00 \u2013 10:00 PM', rating: 4.8, reviewCount: 200,
  };
  now = Date.parse('2026-12-31T18:00:00+08:00');
  const body = { lat: 3.07, lng: 101.5, stalls: [google] };
  const res = await call('/api/stalls/recommendations', { body });
  assert.equal(res.status, 200);
  assert.deepEqual(res.json.results.map((s) => s.id).sort(), ['ChIJnew', 's1']);
  assert.equal(db.data.food_stalls.has('ChIJnew'), false); // ranked, not saved

  const bad = await call('/api/stalls/recommendations', { body: { lat: 3, lng: 101, stalls: 'x' } });
  assert.equal(bad.status, 400);
});
