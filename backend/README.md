# Food Hunter UiTM API

The in-house REST API: Node.js + Express, data in Cloud Firestore.

| Method | Endpoint | Purpose |
|---|---|---|
| GET | `/health` | Check that the server is running (no login needed) |
| GET | `/api/stalls/recommendations?lat=&lng=&radius=&maxPrice=&limit=` | Ranked stalls near a location |
| POST | `/api/stalls/recommendations` | The same ranking, also covering the live Google stalls sent by the app (JSON body: `lat`, `lng`, optional `maxPrice`, `stalls`) |
| GET | `/api/stalls/{id}/wait-time` | Estimated waiting time |
| POST | `/api/crowd-reports` | Check and save a crowd report |

`/api` endpoints need `Authorization: Bearer <Firebase ID token>`. The app sends it.

The rules and the numbers the team chose are at the top of `src/rules.js`.

## Test (no Firebase needed)

Needs Node.js 22 or newer.

```bash
cd backend
npm install
npm test
```

## Deploy to Vercel

1. Firebase console → Project settings → Service accounts → **Generate new
   private key**. Keep the file private: it gives full access to the database.
   Never commit it or send it in a chat.
2. Push the project to the group's **private** GitHub repository.
3. On vercel.com, sign in with GitHub → **Add New → Project** → import the repository.
4. Set **Root Directory** to `backend`.
5. Under **Environment Variables**, add `FIREBASE_SERVICE_ACCOUNT` and paste the
   whole content of the key file as the value.
6. Press **Deploy**, then open `https://<your-address>/health`.
   It should show `{"status":"ok"}`. If it asks you to log in to Vercel, use the
   project's production address, not a preview address.
7. Put the address in `env.json` as `API_BASE_URL` and run the app again.

## Run on your own computer

```powershell
$env:GOOGLE_APPLICATION_CREDENTIALS = "C:\path\to\service-account.json"
npm start
```

In `env.json` use `http://10.0.2.2:8080` for the Android emulator.

## Firestore rules

The API uses the Admin SDK, which is not limited by Firestore security rules.
To make sure crowd reports can only come through the API, block direct writes
to `crowd_reports` in the rules (`allow write: if false;`) once everyone uses
the new version of the app.
