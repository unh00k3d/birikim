# Birikim

Birikim is a personal savings and inflation tracker for Android, built with
Flutter. It brings savings held as gold, foreign currency, crypto, investment
funds, stocks, time deposits and Turkish lira cash into one total, shown in ₺,
US dollars or grams of gold. Next to the nominal return it shows the **real**
return after Turkish inflation (TÜFE), so you can see whether your savings
actually kept their value.

**Author:** Enes Bayram ([@unh00k3d](https://github.com/unh00k3d)), sole developer.

[![Birikim 1.0.0 walkthrough video](docs/screenshots/demo-thumbnail.png)](https://github.com/unh00k3d/birikim/releases/download/v1.0.0/birikim-demo-v1.0.0.mp4)

*1:51 walkthrough on Android (sign-in, live prices, unit switching, nominal vs. TÜFE real return, charts, buys/sells, offline-first sync, dark mode, and the monthly TÜFE action). Also attached alongside the signed APK on the [v1.0.0 release](https://github.com/unh00k3d/birikim/releases/tag/v1.0.0).*

## Screenshots

<p>
  <img src="docs/screenshots/dashboard.png" width="250" alt="Dashboard: total savings, nominal and real return">
  <img src="docs/screenshots/value-chart.png" width="250" alt="Value over time chart and allocation">
  <img src="docs/screenshots/holding-detail.png" width="250" alt="Holding detail with price history">
</p>
<p>
  <img src="docs/screenshots/transaction-form.png" width="250" alt="Recording a sale with the realised gain preview">
  <img src="docs/screenshots/add-holding.png" width="250" alt="Choosing an asset type">
  <img src="docs/screenshots/sign-in.png" width="250" alt="Sign in">
</p>
<p>
  <img src="docs/screenshots/dashboard-dark.png" width="250" alt="Dashboard in the dark theme">
  <img src="docs/screenshots/settings-dark.png" width="250" alt="Settings in the dark theme">
</p>

*Screenshots use the built-in sample portfolio.*

## Features

- **One total** for gold (gram, coins, bilezik, silver), USD/EUR/GBP, crypto,
  TEFAS investment funds, Borsa İstanbul stocks, time deposits and lira cash,
  at live prices.
- **Three units:** switch every figure between ₺, $ and grams of gold.
- **Nominal and real return:** each cash flow is restated with the official
  TÜFE series, so the dashboard shows whether savings beat inflation.
- **Charts:** portfolio value against net invested over time (nominal or
  real), and each instrument's price history with your buys and sells marked.
- **Transactions:** buys and sells with weighted average cost, realised and
  unrealised gain, Turkish number input, past-date price prefill and
  validation (no overselling, whole coins).
- **Time deposits:** simple interest accrued to date, value at maturity and
  days left.
- **Accounts and sync:** email sign-in with Firebase Auth; the portfolio is
  kept in Cloud Firestore and synced across devices. A portfolio kept on the
  phone without an account moves into the account on the first sign-in.
- **Offline first:** last known prices and price history are stored in
  sqflite; saves work offline and sync later. When a price source fails,
  only the affected holdings are flagged.
- **Inflation data** is updated every month by a scheduled GitHub Action from
  TCMB EVDS.
- Light and dark theme, TalkBack labels, large text and reduced motion.

## Design

| | Link |
|---|---|
| Figma file (wireframes, mockups) | <https://www.figma.com/design/Pr5FdvYNYXfzPSoJmyY6W8/Birikim> |
| Figma prototype (starts on the sign-in screen) | <https://www.figma.com/proto/Pr5FdvYNYXfzPSoJmyY6W8/Birikim?node-id=8-39&page-id=0%3A1&starting-point-node-id=8%3A39&scaling=min-zoom&content-scaling=fixed> |
| Design justification | [docs/reports/design-justification.pdf](docs/reports/design-justification.pdf) |
| User flow diagram | [docs/reports/user-flow.pdf](docs/reports/user-flow.pdf) |
| Architecture and protocols | [docs/reports/architecture-protocols.pdf](docs/reports/architecture-protocols.pdf) |
| User story board | [docs/storyboard.pdf](docs/storyboard.pdf) |

The Figma file has three pages: **Cover** (palette and typography),
**Wireframes** (greyscale screens with the transitions between them) and
**Mockups & Prototype** (high-fidelity screens, linked as a clickable
prototype).

## Architecture in short

MVVM with Provider: screens watch `ChangeNotifier` ViewModels, ViewModels talk
to repository interfaces, and all money maths lives in a pure-Dart domain layer
with unit tests. Storage grew in stages behind the same interfaces: in-memory
data first, then sqflite on the phone, then Firebase Auth and Cloud Firestore;
each stage still runs with a build flag.

| Layer | Where | What |
|---|---|---|
| Views | `lib/ui/` | Screens and shared widgets; design tokens in `lib/core/theme/` |
| ViewModels | `lib/ui/**/*_view_model.dart` | Screen state, validation, chart series |
| Domain | `lib/domain/` | Models and `PortfolioCalculator` (average cost, gains, TÜFE restatement) |
| Repositories | `lib/data/repositories/` | Portfolio (memory, sqflite, Firestore), prices, fund and stock search, inflation, auth, settings |
| Sources | `lib/data/remote/`, `lib/data/local/` | HTTPS/JSON clients (Truncgil, CoinGecko, Frankfurter, TEFAS, İş Yatırım), sqflite database |

Firestore security rules (`firestore.rules`) let each user read and write only
their own portfolio. Details: [architecture and protocols](docs/reports/architecture-protocols.pdf),
[docs/05-architecture.md](docs/05-architecture.md) and [docs/](docs/00-index.md).

## Setup and run

Requires Flutter 3.47 (stable) and an Android phone or emulator.

```bash
flutter pub get
flutter run                                     # Android: sign in, portfolio synced with Firestore, live prices
flutter run --dart-define=BACKEND=sqlite        # no account, portfolio kept on the device only
flutter run --dart-define=BACKEND=memory        # sample portfolio in memory, no setup needed
flutter run --dart-define=BACKEND=memory --dart-define=PRICES=sample  # sample portfolio and prices, no network
```

The Firebase configuration for Android is committed, so `flutter run` works
as is. Setting up your own Firebase project, Google sign-in and the monthly
inflation update is described in [docs/09-setup.md](docs/09-setup.md).

### Release build

```bash
flutter build apk --release     # build/app/outputs/flutter-apk/app-release.apk
```

Signed with the key from `android/key.properties` when that file exists
(it is gitignored); otherwise with the debug key. See
[docs/09-setup.md §4](docs/09-setup.md#4-release).

## Tests

```bash
dart format .
flutter analyze
flutter test
```

`flutter test` runs the unit tests (calculations, Turkish number formatting
and parsing, chart series, API clients and repositories against fake HTTP
clients, an in-memory sqflite database and fakes in place of
Firebase) and widget tests for every screen and its states: empty,
loading, offline, failed prices, validation errors, dark theme, large text
and screen-reader labels. The inflation updater has its own Python tests
(`python -m unittest discover -s tool/tufe`).

## Documentation

All project documents are indexed in [docs/00-index.md](docs/00-index.md):
product brief, functional specification, user stories, storyboard,
architecture, data model, external APIs, roadmap and setup. Release notes
are in [CHANGELOG.md](CHANGELOG.md).
