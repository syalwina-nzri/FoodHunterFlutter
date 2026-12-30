# Food Hunter UiTM — Flutter

Flutter rewrite of the native Android (Java) app
[syalwina-nzri/FoodHunterUiTM](https://github.com/syalwina-nzri/FoodHunterUiTM).
It uses the **same Firebase project, package id and Firestore schema**
(`users`, `food_stalls`, `reviews`, `crowd_reports`), so existing data keeps working.

## Setup

1. **Maps key (Android)** – copy `android/secrets.properties.example` to
   `android/secrets.properties` and set `MAPS_API_KEY`.
2. **Places key (Dart)** – create `env.json` in the project root:
   ```json
   { "PLACES_API_KEY": "your_key" }
   ```
3. **Photo uploads (Cloudinary, free tier)** – create a free account at
   cloudinary.com, then *Settings → Upload → Upload presets → Add preset* with
   **Signing mode: Unsigned**. Add to `env.json`:
   ```json
   { "PLACES_API_KEY": "your_key",
     "CLOUDINARY_CLOUD_NAME": "your_cloud_name",
     "CLOUDINARY_UPLOAD_PRESET": "your_unsigned_preset" }
   ```
4. **In-house API** – deploy `backend/` (see `backend/README.md`) and add its
   address to `env.json`: `"API_BASE_URL": "https://your-api.vercel.app"`.
   Crowd reports, waiting times and recommendations need it.
5. Run:
   ```bash
   flutter pub get
   flutter run --dart-define-from-file=env.json
   ```

Both files are included in this private repository, so you can skip creating
them. Do not make the repository public. The key needs **Maps SDK for Android** and
**Places API** enabled, and **billing enabled** on the Google Cloud project
(otherwise Places returns `REQUEST_DENIED`).

> Always run with `--dart-define-from-file=env.json` (plain `flutter run`
> leaves the Places key empty). In VS Code use the included
> `.vscode/launch.json` configurations, which pass it for you.

### Google Sign-In

1. Firebase console → **Authentication → Sign-in method → Google → Enable**.
2. Firebase console → **Project settings → Your apps → Android** → add your
   **SHA-1** (and SHA-256). Debug fingerprints:
   ```bash
   keytool -list -v -keystore %USERPROFILE%\.android\debug.keystore -alias androiddebugkey -storepass android -keypass android
   ```
3. Re-download **google-services.json** into `android/app/` (it must now contain
   an `oauth_client` entry).

### What the Home screen shows

Only real, operating food businesses around the user's GPS position, from
Google Places (restaurant, cafe, takeaway and gerai/hawker/food-court keyword
searches; closed, non-food and out-of-range places are filtered out), plus
stalls saved in Firestore within 5 km.

### Push notifications

The app uses Firebase Cloud Messaging. Alerts are sent by a script that watches
Firestore and must be left running on one computer:

```bash
dart run tool/push_sender.dart
```

It needs a Firebase service account key saved as `tool/service-account.json`
(never commit or share this file).

## Structure

```
lib/
  core/        theme, colors, crowd helpers
  models/      FoodStall (+ open-hours parser), Review, CrowdReport, AppNotification
  services/    PlacesService, FirestoreService, LocationService, prefs, maps launcher
  providers/   StallsProvider  (port of DataManager: Places + Firestore merge/cache)
  screens/     splash, login, register, main_shell (5 tabs), home, map, add, alerts,
               profile, search, stall_detail, review, report, my_*, edit_profile,
               notification_settings, map_picker
  widgets/     StallCard, badges, chips, photo picker
```

## Android → Flutter mapping

| Android                                  | Flutter                                    |
| ---------------------------------------- | ------------------------------------------ |
| Activities / Fragments                   | `screens/*.dart`                           |
| `MainActivity` + BottomNavigationView    | `MainShell` + `NavigationBar`              |
| `DataManager` singleton                  | `StallsProvider` (provider package)        |
| Volley + `PlaceService`                  | `http` + `PlacesService`                   |
| `FusedLocationProviderClient`            | `geolocator`                               |
| Glide                                    | `cached_network_image`                     |
| Google Maps SDK                          | `google_maps_flutter`                      |
| SharedPreferences                        | `shared_preferences`                       |
| Camera/Gallery intents                   | `image_picker`                             |
| RecyclerView adapters                    | `ListView.builder`                         |

## iOS

Add `GoogleService-Info.plist` (Firebase console) to `ios/Runner`, a Maps key
in `AppDelegate`, and the usual `NSLocationWhenInUseUsageDescription` /
`NSCameraUsageDescription` / `NSPhotoLibraryUsageDescription` Info.plist strings.
