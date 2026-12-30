// Entry point: connects the API to Firebase and starts the server.
import express from 'express';
import { applicationDefault, cert, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';

import { createApi } from './api.js';
import { Store } from './store.js';

// On the host the service account JSON is an environment variable. On your own
// computer, GOOGLE_APPLICATION_CREDENTIALS can point to the key file instead.
const key = process.env.FIREBASE_SERVICE_ACCOUNT;
initializeApp({ credential: key ? cert(JSON.parse(key)) : applicationDefault() });

const app = express();
app.disable('x-powered-by');
app.use(
  createApi({
    store: new Store(getFirestore()),
    verifyToken: async (idToken) => {
      const user = await getAuth().verifyIdToken(idToken);
      return { uid: user.uid, name: user.name ?? 'User' };
    },
  }),
);

const port = process.env.PORT ?? 8080;
app.listen(port, () => console.log(`Food Hunter API listening on port ${port}`));
