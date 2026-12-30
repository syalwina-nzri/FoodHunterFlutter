// Business rules of Food Hunter UiTM. Pure functions, no network access.

export const CROWD_SCORES = { low: 1, moderate: 2, high: 3 };

const MINUTE = 60 * 1000;

/** Only reports this recent say anything about the queue right now. */
export const REPORT_WINDOW_MS = 120 * MINUTE;
/** Different people who must agree before a stall's crowd status changes. */
export const VOTES_NEEDED = 3;
/** One person can report the same stall once in this period. */
export const REPORT_COOLDOWN_MS = 10 * MINUTE;

/** Team assumptions: people in the queue at each crowd level... */
export const QUEUE_LENGTH = { low: 2, moderate: 6, high: 12 };
/** ...and minutes needed to serve one person. */
export const SERVICE_MINUTES = 2;

/** Share of each factor in the recommendation score (total 100). */
export const WEIGHTS = { distance: 35, crowd: 30, rating: 20, price: 15 };

/** Each person's newest report inside the window. */
export function latestReports(reports, now) {
  const latest = new Map();
  for (const r of reports) {
    if (!(r.crowdLevel in CROWD_SCORES) || now - r.at > REPORT_WINDOW_MS) continue;
    const seen = latest.get(r.userId);
    if (!seen || r.at > seen.at) latest.set(r.userId, r);
  }
  return [...latest.values()];
}

/**
 * The crowd level backed by enough people and by more people than any other
 * level, or null when the current status should stay.
 */
export function decideCrowd(reports, now) {
  const votes = { low: 0, moderate: 0, high: 0 };
  for (const r of latestReports(reports, now)) votes[r.crowdLevel]++;
  const [first, second] = Object.entries(votes).sort((a, b) => b[1] - a[1]);
  const decided = first[1] >= VOTES_NEEDED && first[1] > second[1] ? first[0] : null;
  return { decided, votes };
}

/**
 * Estimated waiting time in minutes = average queue length x service time.
 * Newer reports weigh more: weight falls from 1 (now) to 0.25 (two hours old).
 */
export function estimateWait(reports, now) {
  const recent = latestReports(reports, now);
  if (recent.length === 0) {
    return { available: false, estimatedWaitMinutes: null, reportsUsed: 0, confidence: 'none' };
  }
  let people = 0;
  let weights = 0;
  for (const r of recent) {
    const age = Math.max(0, now - r.at) / REPORT_WINDOW_MS;
    const weight = 1 - 0.75 * age;
    people += weight * QUEUE_LENGTH[r.crowdLevel];
    weights += weight;
  }
  return {
    available: true,
    estimatedWaitMinutes: Math.round((people / weights) * SERVICE_MINUTES),
    reportsUsed: recent.length,
    confidence: recent.length >= 5 ? 'high' : recent.length >= 3 ? 'medium' : 'low',
  };
}

/** Great-circle (haversine) distance in metres. */
export function distanceMeters(lat1, lng1, lat2, lng2) {
  const rad = (d) => (d * Math.PI) / 180;
  const a =
    Math.sin(rad(lat2 - lat1) / 2) ** 2 +
    Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(rad(lng2 - lng1) / 2) ** 2;
  return 2 * 6371000 * Math.asin(Math.sqrt(a));
}

/** Lowest price in "RM 5-10"; 0 for "Free"; null when no price is known. */
export function minPrice(price) {
  if (/^free$/i.test(price.trim())) return 0;
  const m = price.match(/\d+(\.\d+)?/);
  return m ? Number(m[0]) : null;
}

/** Day (0 = Monday) and minutes since midnight in Malaysia (UTC+8, no DST). */
function malaysiaTime(now) {
  const d = new Date(now + 8 * 60 * MINUTE);
  return { day: (d.getUTCDay() + 6) % 7, minutes: d.getUTCHours() * 60 + d.getUTCMinutes() };
}

function parseTime(text) {
  const m = text.trim().match(/^(\d{1,2})(?::(\d{2}))?\s*(am|pm)?$/);
  if (!m) return null;
  let hour = Number(m[1]);
  if (m[3] === 'pm' && hour !== 12) hour += 12;
  if (m[3] === 'am' && hour === 12) hour = 0;
  return hour > 24 ? null : hour * 60 + Number(m[2] ?? 0);
}

/** true / false, or null when the opening hours are unknown. */
export function isOpen(stall, now) {
  const { day, minutes } = malaysiaTime(now);
  const raw = stall.weeklyHours?.length === 7 ? stall.weeklyHours[day] : stall.operatingHours;
  const hours = (raw ?? '').toLowerCase().replace(/[–—]/g, '-').replace(/\s+/g, ' ').trim();
  if (/24 ?hours|24hr|24\/7/.test(hours)) return true;
  if (hours.includes('closed')) return false;
  let known = false;
  for (const range of hours.split(',')) {
    let [from = '', to = ''] = range.split('-').map((t) => t.trim());
    // "5:00 - 10:00 pm": the start shares the end's am/pm.
    const meridiem = to.match(/[ap]m$/)?.[0];
    if (meridiem && !/[ap]m$/.test(from)) from += ` ${meridiem}`;
    const [open, close] = [parseTime(from), parseTime(to)];
    if (open == null || close == null) continue;
    known = true;
    const inside =
      close > open ? minutes >= open && minutes <= close : minutes >= open || minutes <= close;
    if (inside) return true;
  }
  return known ? false : null;
}

/**
 * Ranks stalls for a student at (lat, lng). Closed stalls, stalls outside the
 * radius and stalls above maxPrice are removed; the rest get a score of 0-100.
 */
export function recommend(stalls, reportsByStall, { lat, lng, radius, maxPrice, limit }, now) {
  const ranked = [];
  for (const s of stalls) {
    const distance = distanceMeters(lat, lng, s.latitude, s.longitude);
    if (distance > radius || isOpen(s, now) === false) continue;
    const price = minPrice(s.priceRange);
    if (maxPrice != null && (price == null || price > maxPrice)) continue;

    const recent = latestReports(reportsByStall.get(s.id) ?? [], now);
    const wait = estimateWait(recent, now);
    const avgCrowd = recent.length
      ? recent.reduce((sum, r) => sum + CROWD_SCORES[r.crowdLevel], 0) / recent.length
      : 2; // unknown counts as average, not as empty

    const parts = {
      distance: 1 - distance / radius,
      crowd: (3 - avgCrowd) / 2,
      // Three imaginary 3.5-star reviews stop one 5-star review from winning.
      rating: (s.rating * s.reviewCount + 3.5 * 3) / (s.reviewCount + 3) / 5,
      price: price == null ? 0.5 : Math.max(0, 1 - price / 30),
    };
    const score = Object.entries(WEIGHTS).reduce((sum, [k, w]) => sum + w * parts[k], 0);

    const reasons = [];
    if (distance <= 500) reasons.push('Near you');
    if (recent.length && avgCrowd < 1.5) reasons.push('Low crowd now');
    if (s.reviewCount > 0 && s.rating >= 4) reasons.push('Highly rated');
    if (price != null && price <= 5) reasons.push('Budget friendly');

    ranked.push({
      ...s,
      distanceMeters: Math.round(distance),
      score: Math.round(score * 10) / 10,
      estimatedWaitMinutes: wait.estimatedWaitMinutes,
      reasons,
    });
  }
  // The same shop can be saved twice (community entry and Google copy).
  const names = new Set();
  return ranked
    .sort((a, b) => b.score - a.score || a.distanceMeters - b.distanceMeters)
    .filter((s) => {
      const name = s.stallName.toLowerCase().replace(/[^\p{L}\p{N}]/gu, '') || s.id;
      return !names.has(name) && names.add(name);
    })
    .slice(0, limit);
}
