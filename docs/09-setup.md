# Setup

## 1. Flutter

Flutter **3.47** (stable) / Dart 3.13. Check with `flutter doctor`; you need
Android Studio's SDK + an emulator or a real phone (USB debugging on).

```bash
flutter pub get
flutter analyze
flutter test
```

`flutter run` will show **"Firebase başlatılamadı"** until step 2 is done.

## 2. Firebase (once)

1. <https://console.firebase.google.com> → **Add project** "birikim" (Analytics off is fine).
2. Install the CLIs:
   ```bash
   npm install -g firebase-tools
   dart pub global activate flutterfire_cli
   firebase login
   ```
3. From the repo root:
   ```bash
   flutterfire configure --project=<your-project-id> --platforms=android,ios
   ```
   This **overwrites `lib/firebase_options.dart`** and adds
   `android/app/google-services.json`. Commit both (they are not secrets).
4. Console → **Authentication** → Sign-in method → enable **Email/Password** and **Google**.
5. Console → **Firestore Database** → Create database (production mode, region `europe-west`).
6. Deploy the rules:
   ```bash
   firebase init firestore     # choose the existing project, keep firestore.rules
   firebase deploy --only firestore:rules
   ```
7. **Google sign-in on Android** needs the SHA-1 fingerprint:
   ```bash
   cd android && ./gradlew signingReport
   ```
   Copy the `SHA1` of the `debug` variant → Console → Project settings → Android app → Add fingerprint.
   Each machine has its own debug key — add one per machine you build on.
8. **TÜFE:** paste the whole `months` map into `inflation/tufe` once
   (see `06-data-model.md`).

Android `minSdk`: Firebase needs **23+**. If the build complains, set
`minSdk = 23` in `android/app/build.gradle.kts`.

## 3. Viewing the design

Open `docs/design/prototype/Birikim Overview.dc.html` in Chrome (all screens),
or `Birikim.dc.html` for the clickable prototype. Screenshots are in
`docs/design/screens/` (index: `INDEX.md`).

## 4. Release

```bash
flutter build apk --release     # build/app/outputs/flutter-apk/app-release.apk
```
