// Routes, input checks and error responses.
import express from 'express';

import { CROWD_SCORES, VOTES_NEEDED, estimateWait, recommend } from './rules.js';
import { ApiError } from './store.js';

const bad = (message) => new ApiError(400, 'INVALID_INPUT', message);

function number(query, name, { min, max, fallback }) {
  const raw = query[name];
  if (raw === undefined || raw === '') {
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

/** @param verifyToken async (idToken) => { uid, name } ; throws when invalid */
export function createApi({ store, verifyToken, clock = Date.now }) {
  const api = express.Router();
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

  api.get('/api/stalls/recommendations', async (req, res) => {
    const options = {
      lat: number(req.query, 'lat', { min: -90, max: 90 }),
      lng: number(req.query, 'lng', { min: -180, max: 180 }),
      radius: number(req.query, 'radius', { min: 100, max: 10000, fallback: 5000 }),
      maxPrice: number(req.query, 'maxPrice', { min: 0, max: 1000, fallback: null }),
      limit: Math.floor(number(req.query, 'limit', { min: 1, max: 50, fallback: 10 })),
    };
    const now = clock();
    const [stalls, reports] = await Promise.all([store.stalls(now), store.recentReports(now)]);
    const results = recommend(stalls, Map.groupBy(reports, (r) => r.stallId), options, now);
    res.json({ count: results.length, results });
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
