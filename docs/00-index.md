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
| 07 | [External APIs](07-external-apis.md) | Truncgil, CoinGecko, Frankfurter, TCMB EVDS |
| 08 | [Implementation plan](08-roadmap.md) | Stages and tasks to v1.0.0, definition of done, risks, cut list |
| 09 | [Setup](09-setup.md) | Flutter, Firebase configuration, TÜFE updates, release |

## Where to start coding

1. `flutter run` — no setup needed: stage 1 runs on sample data without Firebase
   (`08-roadmap.md` explains the stages, `09-setup.md` the flags).
2. Build the shared widgets listed at the end of `05-architecture.md`.
3. Pick a story from `03-user-stories.md`; each screen file has a `TODO(...)`
   pointing to its stories and screenshots, and its ViewModel already holds
   the logic. Replace the `PlaceholderScreen` with the real UI.
4. Keep `flutter analyze` and `flutter test` green.
