# Birikim

Birikim is a personal savings and inflation tracker for Android, built with
Flutter. It brings savings held as gold, foreign currency, crypto, investment
funds, stocks, time deposits and Turkish lira cash into one total, shown in ₺,
US dollars or grams of gold. Next to the nominal return it shows the **real**
return after Turkish inflation (TÜFE), so you can see whether your savings
actually kept their value.

**Author:** Enes Bayram ([@unh00k3d](https://github.com/unh00k3d)), sole developer.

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
with unit tests. Storage grows in stages behind the same interfaces: in-memory
data first, then sqflite on the phone, then Firebase Auth and Cloud Firestore.
Prices come from public HTTPS/JSON APIs; inflation data is updated by a
scheduled GitHub Action. Details: [architecture and protocols](docs/reports/architecture-protocols.pdf)
and [docs/](docs/00-index.md).

## Run it

Requires Flutter 3.47 (stable) and an Android emulator or phone.

```bash
flutter pub get
flutter run                                     # Android: sign in, portfolio synced with Firestore
flutter run --dart-define=BACKEND=sqlite        # no account, portfolio kept on the device only
flutter run --dart-define=BACKEND=memory        # sample portfolio in memory, no setup needed
flutter run --dart-define=PRICES=sample         # fixed sample prices, no network
flutter test
```

Firebase setup and the other build flags are in [docs/09-setup.md](docs/09-setup.md).

## Documentation

All project documents are indexed in [docs/00-index.md](docs/00-index.md):
product brief, functional specification, user stories, storyboard,
architecture, data model, external APIs, roadmap and setup.
