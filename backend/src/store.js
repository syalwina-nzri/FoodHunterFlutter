// All Cloud Firestore access of the API.
import { FieldValue, Timestamp } from 'firebase-admin/firestore';

import { CROWD_SCORES, REPORT_COOLDOWN_MS, REPORT_WINDOW_MS, decideCrowd } from './rules.js';

const STALL_CACHE_MS = 60 * 1000;

export class ApiError extends Error {
  constructor(status, code, message, extra = {}) {
    super(message);
    Object.assign(this, { status, code, extra });
  }
}

function toStall(doc) {
  const d = doc.data();
  // Copies of Google places hold the hours of the day they were saved, which
  // may be wrong today. Trust them only when all seven days are known.
  const oldCopy = d.isFromGoogleAPI === true && d.isSeeded !== true;
  if (!d.stallName || typeof d.latitude !== 'number' || typeof d.longitude !== 'number') return null;
  return {
    id: doc.id,
    stallName: d.stallName,
    location: d.location ?? '',
    latitude: d.latitude,
    longitude: d.longitude,
    priceRange: d.priceRange ?? 'Price N/A',
    operatingHours: (!oldCopy && d.operatingHours) || 'Unknown',
    weeklyHours: d.weeklyHours ?? null,
    description: d.description ?? '',
    crowdLevel: d.crowdLevel || 'low',
    rating: d.rating ?? 0,
    reviewCount: d.reviewCount ?? 0,
    imageUrl: d.imageUrl ?? '',
    tags: d.tags ?? [],
  };
}

function toReport(doc) {
  const d = doc.data();
  return {
    stallId: d.stallId,
    userId: d.userId,
    crowdLevel: d.crowdLevel,
    at: d.timestamp.toMillis(),
  };
}

export class Store {
  #cache = null;

  constructor(db) {
    this.db = db;
  }

  /** Every report of the last two hours. Needs no composite index. */
  #recentReports(now) {
    return this.db
      .collection('crowd_reports')
      .where('timestamp', '>=', Timestamp.fromMillis(now - REPORT_WINDOW_MS));
  }

  /** Stall list, kept for a minute to save Firestore reads. */
  async stalls(now) {
    if (!this.#cache || now - this.#cache.at > STALL_CACHE_MS) {
      const snap = await this.db.collection('food_stalls').get();
      this.#cache = { at: now, list: snap.docs.map(toStall).filter(Boolean) };
    }
    return this.#cache.list;
  }

  async stallExists(id) {
    return (await this.db.collection('food_stalls').doc(id).get()).exists;
  }

  async recentReports(now) {
    return (await this.#recentReports(now).get()).docs.map(toReport);
  }

  /**
   * Checks the cooldown, saves the report and updates the stall's status.
   * One transaction, so two quick taps cannot both pass the cooldown check.
   */
  addReport({ user, stallId, crowdLevel, note }, now) {
    const stallRef = this.db.collection('food_stalls').doc(stallId);
    const reportRef = this.db.collection('crowd_reports').doc();
    return this.db.runTransaction(async (tx) => {
      const stall = await tx.get(stallRef);
      if (!stall.exists) throw new ApiError(404, 'STALL_NOT_FOUND', 'Stall not found');
      const reports = (await tx.get(this.#recentReports(now))).docs
        .map(toReport)
        .filter((r) => r.stallId === stallId);

      const mine = reports.filter((r) => r.userId === user.uid).map((r) => r.at);
      const waitMs = mine.length ? Math.max(...mine) + REPORT_COOLDOWN_MS - now : 0;
      if (waitMs > 0) {
        const minutes = Math.ceil(waitMs / 60000);
        throw new ApiError(
          429,
          'REPORT_TOO_SOON',
          `You reported this stall recently. Try again in ${minutes} minute${minutes === 1 ? '' : 's'}.`,
          { retryAfterSeconds: Math.ceil(waitMs / 1000) },
        );
      }

      const { decided, votes } = decideCrowd(
        [...reports, { stallId, userId: user.uid, crowdLevel, at: now }],
        now,
      );
      tx.set(reportRef, {
        reportId: reportRef.id,
        userId: user.uid,
        userName: user.name,
        stallId,
        stallName: stall.data().stallName ?? '',
        crowdLevel,
        crowdScore: CROWD_SCORES[crowdLevel],
        note,
        timestamp: FieldValue.serverTimestamp(),
      });
      if (decided) tx.update(stallRef, { crowdLevel: decided });
      return {
        reportId: reportRef.id,
        crowdLevel: decided ?? (stall.data().crowdLevel || 'low'),
        votes: votes[crowdLevel],
      };
    });
  }
}
