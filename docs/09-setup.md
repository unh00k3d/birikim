# Setup

## 1. Flutter

Flutter **3.47** (stable) / Dart 3.13. Check with `flutter doctor`; you need
Android Studio's SDK + an emulator or a real phone (USB debugging on).

```bash
flutter pub get
flutter analyze
flutter test
```

`flutter run` with no flags uses the **Firebase backend on Android**: sign-in
and a portfolio synced with Firestore, with live prices (uses the committed
Firebase config of project `birikim-38fb5`; step 2 is only for your own
project). On platforms without a Firebase config the default is the sqflite
backend. The other backends need no account or setup:

```bash
flutter run --dart-define=BACKEND=sqlite               # stage 4: no account, portfolio on the device
flutter run --dart-define=BACKEND=memory               # stages 1–3: sample portfolio in memory
flutter run --dart-define=BACKEND=memory --dart-define=SEED_SAMPLE=false   # empty state
flutter run --dart-define=PRICES=sample                # fixed sample prices, no network
```

In VS Code, put the flags in `.vscode/launch.json` → `"args": ["--dart-define=PRICES=live"]`.

## 2. Firebase (stage 5, once)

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
5. Console → **Firestore Database** → Create database (production mode). The
   project's database is in `nam5` (United States multi-region); the region
   can't be changed once the database exists.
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
   Each machine has its own debug key — add one per machine you build on,
   and add the release key's SHA-1 and SHA-256 as well (§4).
   Run `flutterfire configure` again once Google is enabled, so
   `google-services.json` gets its OAuth client. Without that setup, hide
   the "Google ile devam et" button with
   `flutter run --dart-define=GOOGLE_SIGN_IN=false`.
8. **TÜFE updates:** Console → Project settings → Service accounts → Generate
   new private key. In GitHub → Settings → Secrets → Actions add
   `FIREBASE_SERVICE_ACCOUNT` (the JSON) and `EVDS_API_KEY` (from
   evds3.tcmb.gov.tr). Then run the "TÜFE update" workflow once by hand
   (Actions → Run workflow) to fill `inflation/tufe`. After that it runs by
   itself every month.

Android `minSdk`: Firebase needs **23+**. If the build complains, set
`minSdk = 23` in `android/app/build.gradle.kts`.

## 3. Viewing the design

Open `docs/design/prototype/Birikim Overview.dc.html` in Chrome (all screens),
or `Birikim.dc.html` for the clickable prototype. Screenshots are in
`docs/design/screens/` (index: `INDEX.md`).

## 4. Release

The version comes from `pubspec.yaml` (`version: 1.0.0+1`: name 1.0.0,
version code 1); `AppConfig.version` shows it in S6 and a test keeps the two
in step.

Release builds are signed with the key named in `android/key.properties`.
That file and the keystore are **never committed** (`android/.gitignore`
ignores `key.properties`, `*.jks` and `*.keystore`). Create a keystore once,
outside the repo:

```bash
keytool -genkeypair -v -keystore ~/keys/birikim-release.jks -storetype PKCS12 \
  -alias birikim -keyalg RSA -keysize 2048 -validity 10000
```

and `android/key.properties`:

```properties
storePassword=<password>
keyPassword=<same password; PKCS12 uses one>
keyAlias=birikim
storeFile=/home/<you>/keys/birikim-release.jks
```

Without `android/key.properties` the release build is signed with the debug
key, so anyone can build it (but not publish it as an update of a
release-signed install). Keep a backup of the keystore and its password:
an app signed with a lost key can't be updated.

```bash
flutter build apk --release     # build/app/outputs/flutter-apk/app-release.apk
keytool -printcert -jarfile build/app/outputs/flutter-apk/app-release.apk   # check the signer
```

A release-signed APK doesn't install over a debug or profile build of the
app (different signature): uninstall that first, which removes its local
data.
