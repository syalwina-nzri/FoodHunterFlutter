// Routes, input checks and error responses.
import express from 'express';

import { CROWD_SCORES, VOTES_NEEDED, estimateWait, recommend } from './rules.js';
import { ApiError } from './store.js';

const bad = (message) => new ApiError(400, 'INVALID_INPUT', message);

function number(query, name, { min, max, fallback }) {
  const raw = query[name];
  if (raw === undefined || raw === null || raw === '') {
    if (fallback !== undefined) return fallback;
    throw bad(`${name} is required`);
  }
  const value = Number(raw);
  if (!Number.isFinite(value) || value < min || value > max) {
    throw bad(`${name} must be a number from ${min} to ${max}`);
  }
  return value;
}

function stallIdFrom(value) {
  if (typeof value !== 'string' || !/^[^/]{1,200}$/.test(value) || /^\.{1,2}$/.test(value)) {
    throw bad('stallId is missing or invalid');
  }
  return value;
}

const MAX_SENT_STALLS = 150;

/** A live Google stall sent by the app: keep only known fields of the right type. */
function sentStall(s) {
  if (!s || typeof s !== 'object') throw bad('each stall must be an object');
  const text = (v, fallback = '') => (typeof v === 'string' ? v.slice(0, 300) : fallback);
  const count = (v, max) => (Number.isFinite(v) && v >= 0 ? Math.min(v, max) : 0);
  const { latitude, longitude } = s;
  if (!text(s.stallName) || !Number.isFinite(latitude) || !Number.isFinite(longitude)) {
    throw bad('each stall needs stallName, latitude and longitude');
  }
  return {
    id: stallIdFrom(s.id),
    stallName: text(s.stallName),
    location: text(s.location),
    latitude,
    longitude,
    priceRange: text(s.priceRange, 'Price N/A'),
    operatingHours: text(s.operatingHours, 'Unknown'),
    description: text(s.description),
    crowdLevel: Object.hasOwn(CROWD_SCORES, s.crowdLevel) ? s.crowdLevel : 'low',
    rating: count(s.rating, 5),
    reviewCount: count(s.reviewCount, 1e7),
    tags: Array.isArray(s.tags) ? s.tags.slice(0, 10).map((t) => text(t)) : [],
  };
}

/** Saved stalls plus the app's live ones; the saved crowd status and week hours win. */
function withSent(saved, sent) {
  const byId = new Map(saved.map((s) => [s.id, s]));
  for (const s of sent) {
    const old = byId.get(s.id);
    byId.set(s.id, {
      imageUrl: '',
      weeklyHours: null,
      ...old,
      ...s,
      crowdLevel: old?.crowdLevel ?? s.crowdLevel,
    });
  }
  return [...byId.values()];
}

/** @param verifyToken async (idToken) => { uid, name } ; throws when invalid */
export function createApi({ store, verifyToken, clock = Date.now }) {
  const api = express.Router();
  // The recommendation request carries a list of stalls, so it may be larger.
  api.use('/api/stalls/recommendations', express.json({ limit: '300kb' }));
  api.use(express.json({ limit: '10kb' }));

  api.get('/health', (_req, res) => res.json({ status: 'ok' }));

  // Everything under /api needs a signed-in Food Hunter user.
  api.use('/api', async (req, _res, next) => {
    const token = req.get('authorization')?.match(/^Bearer (.+)$/)?.[1];
    if (!token) throw new ApiError(401, 'UNAUTHENTICATED', 'Please log in first');
    try {
      req.user = await verifyToken(token);
    } catch {
      throw new ApiError(401, 'UNAUTHENTICATED', 'Your session is invalid. Please log in again.');
    }
    next();
  });

  async function sendRecommendations(res, input, sent) {
    const options = {
      lat: number(input, 'lat', { min: -90, max: 90 }),
      lng: number(input, 'lng', { min: -180, max: 180 }),
      radius: number(input, 'radius', { min: 100, max: 10000, fallback: 5000 }),
      maxPrice: number(input, 'maxPrice', { min: 0, max: 1000, fallback: null }),
      limit: Math.floor(number(input, 'limit', { min: 1, max: 50, fallback: 10 })),
    };
    const now = clock();
    const [saved, reports] = await Promise.all([store.stalls(now), store.recentReports(now)]);
    const stalls = withSent(saved, sent);
    const results = recommend(stalls, Map.groupBy(reports, (r) => r.stallId), options, now);
    res.json({ count: results.length, results });
  }

  api.get('/api/stalls/recommendations', (req, res) => sendRecommendations(res, req.query, []));

  // Same ranking, also covering the live Google Places stalls the app has loaded.
  api.post('/api/stalls/recommendations', (req, res) => {
    const sent = req.body?.stalls;
    if (!Array.isArray(sent) || sent.length > MAX_SENT_STALLS) {
      throw bad(`stalls must be a list of up to ${MAX_SENT_STALLS}`);
    }
    return sendRecommendations(res, req.body, sent.map(sentStall));
  });

  api.get('/api/stalls/:id/wait-time', async (req, res) => {
    const id = stallIdFrom(req.params.id);
    const now = clock();
    const [exists, reports] = await Promise.all([store.stallExists(id), store.recentReports(now)]);
    if (!exists) throw new ApiError(404, 'STALL_NOT_FOUND', 'Stall not found');
    res.json({ stallId: id, ...estimateWait(reports.filter((r) => r.stallId === id), now) });
  });

  api.post('/api/crowd-reports', async (req, res) => {
    const { crowdLevel, note = '' } = req.body ?? {};
    const stallId = stallIdFrom(req.body?.stallId);
    if (typeof crowdLevel !== 'string' || !Object.hasOwn(CROWD_SCORES, crowdLevel)) {
      throw bad('crowdLevel must be low, moderate or high');
    }
    if (typeof note !== 'string' || note.length > 300) {
      throw bad('note must be text of up to 300 characters');
    }
    const saved = await store.addReport(
      { user: req.user, stallId, crowdLevel, note: note.trim() },
      clock(),
    );
    res.status(201).json({ ...saved, votesNeeded: VOTES_NEEDED });
  });

  api.use((_req, _res) => {
    throw new ApiError(404, 'NOT_FOUND', 'Endpoint not found');
  });

  // Four parameters: this is how Express recognises an error handler.
  api.use((err, _req, res, _next) => {
    if (err instanceof ApiError) {
      if (err.extra.retryAfterSeconds) res.set('Retry-After', String(err.extra.retryAfterSeconds));
      return res.status(err.status).json({ error: { code: err.code, message: err.message } });
    }
    if (err.status >= 400 && err.status < 500) {
      return res
        .status(err.status)
        .json({ error: { code: 'INVALID_INPUT', message: 'The request could not be read' } });
    }
    console.error(err);
    res.status(500).json({ error: { code: 'INTERNAL', message: 'Something went wrong' } });
  });

  return api;
}
