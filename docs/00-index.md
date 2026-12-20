# Birikim — documentation

| # | Document | What's in it |
|---|---|---|
| 01 | [Product brief](01-product-brief.md) | Title, Turkish description, problem, scope, technology map |
| 02 | [Functional spec](02-functional-spec.md) | Screens, rules, states, **calculations (§8)** — behaviour source of truth |
| — | [Design handoff](design/design-handoff.md) | Look, layout, copy, motion — visual source of truth (+ `screens/`, `prototype/`, `tokens.json`) |
| 03 | [User stories](03-user-stories.md) | Backlog by epic with acceptance criteria, priority, status |
| 04 | [Storyboard](04-storyboard.md) | Screen map and user flows frame by frame |
| — | [Visual story board](storyboard.html) | Flows as phone-frame lanes with story tags + coverage matrix (also `storyboard.png`, `storyboard.pdf`) |
| 05 | [Architecture](05-architecture.md) | MVVM + Provider, layers, ViewModels, navigation, offline, folders |
| 06 | [Data model](06-data-model.md) | Firestore, security rules, sqflite, preferences, instrument catalogue |
| 07 | [External APIs](07-external-apis.md) | Truncgil, CoinGecko, TEFAS, İş Yatırım, Frankfurter, TCMB EVDS |
| 08 | [Implementation plan](08-roadmap.md) | Stages and tasks to v1.0.0, definition of done, risks, cut list |
| 09 | [Setup](09-setup.md) | Flutter, build flags, Firebase configuration, TÜFE updates, release signing |

## Where to start coding

1. `flutter run --dart-define=BACKEND=memory --dart-define=PRICES=sample` —
   no setup, no network: the design's sample portfolio. Plain `flutter run`
   uses Firebase on Android (`09-setup.md` explains the flags).
2. Reuse the shared widgets in `lib/ui/shared/` (listed at the end of
   `05-architecture.md`).
3. Stories in `03-user-stories.md` give the acceptance criteria and the
   design screenshots; behaviour and calculations are in
   `02-functional-spec.md`.
4. Keep `dart format .`, `flutter analyze` and `flutter test` green.
