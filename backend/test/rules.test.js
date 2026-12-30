import assert from 'node:assert/strict';
import { test } from 'node:test';

import { decideCrowd, distanceMeters, estimateWait, isOpen, minPrice, recommend } from '../src/rules.js';

const now = Date.parse('2026-12-31T12:00:00+08:00'); // Thursday noon in Malaysia
const report = (userId, crowdLevel, minutesAgo = 0) => ({ userId, crowdLevel, at: now - minutesAgo * 60000 });
const at = (time) => Date.parse(`2026-12-31T${time}:00+08:00`);

test('crowd status needs three different people', () => {
  assert.equal(decideCrowd([report('a', 'high'), report('b', 'high')], now).decided, null);
  assert.equal(decideCrowd(['a', 'a', 'a'].map((u) => report(u, 'high')), now).decided, null);
  assert.equal(decideCrowd(['a', 'b', 'c'].map((u) => report(u, 'high')), now).decided, 'high');
});

test('old and replaced reports do not count', () => {
  const base = [report('a', 'high'), report('b', 'high')];
  assert.equal(decideCrowd([...base, report('c', 'high', 121)], now).decided, null);
  assert.equal(decideCrowd([...base, report('c', 'high', 30), report('c', 'low')], now).decided, null);
});

test('a tie keeps the current status', () => {
  const r = [...'abc'].map((u) => report(u, 'high')).concat([...'def'].map((u) => report(u, 'low')));
  assert.equal(decideCrowd(r, now).decided, null);
});

test('waiting time = average queue x service time', () => {
  assert.equal(estimateWait([], now).available, false);
  assert.equal(estimateWait([report('a', 'low')], now).estimatedWaitMinutes, 4);
  assert.equal(estimateWait([report('a', 'high')], now).estimatedWaitMinutes, 24);
  const mixed = estimateWait([report('a', 'low'), report('b', 'moderate'), report('c', 'high')], now);
  assert.deepEqual([mixed.estimatedWaitMinutes, mixed.confidence], [13, 'medium']);
});

test('newer reports weigh more', () => {
  const r = estimateWait([report('a', 'high'), report('b', 'low', 120)], now);
  assert.equal(r.estimatedWaitMinutes, 20); // (12 + 0.25*2) / 1.25 * 2
});

test('prices, distance and opening hours', () => {
  assert.equal(minPrice('RM 5-10'), 5);
  assert.equal(minPrice('Free'), 0);
  assert.equal(minPrice('Price N/A'), null);
  assert.ok(Math.abs(distanceMeters(3, 101, 3.01, 101) - 1112) < 1);
  const h = (operatingHours, time) => isOpen({ operatingHours }, at(time));
  assert.equal(h('7:00 AM – 3:00 PM', '12:00'), true);
  assert.equal(h('7:00am - 11:00am, 5:00pm - 10:00pm', '12:00'), false);
  assert.equal(h('6:00pm - 2:00am', '00:30'), true);
  assert.equal(h('08:00 - 22:00', '23:00'), false);
  assert.equal(h('Open 24 hours', '03:00'), true);
  assert.equal(h('Unknown', '12:00'), null);
  const weeklyHours = Array(7).fill('Closed').with(3, '8:00 AM - 5:00 PM');
  assert.equal(isOpen({ weeklyHours }, now), true); // index 3 = Thursday
});

const stall = (id, over = {}) => ({
  id, stallName: id, latitude: 3.07, longitude: 101.5, priceRange: 'RM 5-10', operatingHours: 'Unknown', rating: 0, reviewCount: 0, ...over,
});
const here = { lat: 3.07, lng: 101.5, radius: 5000, maxPrice: null, limit: 10 };

test('recommendations: quieter, better rated and nearer stalls come first', () => {
  const ids = (list, reports = new Map()) => recommend(list, reports, here, now).map((s) => s.id);
  assert.deepEqual(ids([stall('far', { latitude: 3.09 }), stall('near')]), ['near', 'far']);
  assert.deepEqual(ids([stall('bad', { rating: 2, reviewCount: 20 }), stall('good', { rating: 5, reviewCount: 20 })]), ['good', 'bad']);
  const reports = new Map([['busy', [report('a', 'high')]], ['quiet', [report('a', 'low')]]]);
  assert.deepEqual(ids([stall('busy'), stall('unknown'), stall('quiet')], reports), ['quiet', 'unknown', 'busy']);
});

test('recommendations: a shop saved twice is listed once', () => {
  const list = [stall('1', { stallName: 'Kafe Ali' }), stall('2', { stallName: 'KAFE ALI!', latitude: 3.08 })];
  assert.deepEqual(recommend(list, new Map(), here, now).map((s) => s.id), ['1']);
});

test('recommendations: closed, far and expensive stalls are removed', () => {
  const list = [
    stall('ok'), stall('closed', { operatingHours: '6:00pm - 9:00pm' }), stall('away', { latitude: 4 }),
    stall('dear', { priceRange: 'RM 30-50' }), stall('noprice', { priceRange: 'Price N/A' }),
  ];
  const got = recommend(list, new Map(), { ...here, maxPrice: 10 }, now);
  assert.deepEqual(got.map((s) => s.id), ['ok']);
  assert.ok(got[0].score > 0 && got[0].score <= 100);
});
