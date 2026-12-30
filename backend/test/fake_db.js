// Small in-memory stand-in for the parts of Firestore that Store uses.
import { Timestamp } from 'firebase-admin/firestore';

export class FakeDb {
  data = { food_stalls: new Map(), crowd_reports: new Map() };
  #next = 1;
  constructor(clock) {
    this.clock = clock;
  }
  #snap(ref) {
    const d = this.data[ref.col].get(ref.id);
    return { id: ref.id, exists: d !== undefined, data: () => d };
  }
  collection(col) {
    const query = (keep) => ({
      where: (field, op, value) => {
        if (op !== '>=') throw new Error('unsupported');
        return query((d) => d[field].toMillis() >= value.toMillis());
      },
      get: async () => ({
        docs: [...this.data[col]].filter(([, d]) => keep(d)).map(([id]) => this.#snap({ col, id })),
      }),
    });
    return {
      ...query(() => true),
      doc: (id = `auto${this.#next++}`) => {
        const ref = { col, id };
        ref.get = async () => this.#snap(ref);
        return ref;
      },
    };
  }
  async runTransaction(fn) {
    const writes = [];
    const result = await fn({
      get: (r) => r.get(),
      set: (r, d) => writes.push([r, d]),
      update: (r, d) => writes.push([r, { ...this.data[r.col].get(r.id), ...d }]),
    });
    for (const [r, d] of writes) {
      if (r.col === 'crowd_reports') d.timestamp = Timestamp.fromMillis(this.clock());
      this.data[r.col].set(r.id, d);
    }
    return result;
  }
}
