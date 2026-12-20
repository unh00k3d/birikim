# Implementation plan & roadmap

The app is built **in stages**. The UI comes first with sample data, then live
prices, then local storage, then Firebase. Every stage ends with a working app
on a phone.

This is possible because the ViewModels only depend on **repository
interfaces**; each stage swaps in a new implementation (see §3).

**Code freeze Sun 20 Dec** (`v1.0.0`). Planned effort ≈ 90 h for one developer
(≈ 12 h a week); a few items are marked *if time* to fit.

**Status:** stages 1–7 are implemented and tested; the app is at version
1.0.0. Left for the release: tag `v1.0.0`, attach the APK to a GitHub
release, and the 2-minute video. Every *if time* item below was done except
the two stretch stories (US-8.1 home-screen widgets, US-8.2 family
portfolio).

## 1. Stages at a glance

| Stage | Dates | What the app can do at the end | Backend | Prices |
|---|---|---|---|---|
| **1 UI with sample data** | 2 → 22 Nov | Every screen built from the design, working on sample data; add/edit/delete in memory | `memory` | `sample` |
| **2 Live prices** | 23 → 24 Nov | Real prices from Truncgil + CoinGecko, refresh, loading/error/failed states | `memory` | `live` |
| **3 Design documents, funds & stocks** | 1 → 27 Nov | Design and architecture documents, Figma wireframes and prototype; then funds (TEFAS) and stocks (BIST); fixes | `memory` | `live` |
| **4 Local database** | 28 Nov → 3 Dec | Data survives restarts; price cache + history; fully offline | `sqlite` | `live` |
| **5 Firebase** | 4 → 9 Dec | Email accounts (S1), cloud sync across devices, security rules, shared TÜFE updated monthly by a GitHub Action | `firebase` | `live` |
| **6 Charts & motion** | 10 → 16 Dec | Value chart and core motion (price chart, haptics if time) | `firebase` | `live` |
| **7 Release** | 17 → 20 Dec | Polish, dark theme pass, accessibility, icon, signed APK, README, video → **v1.0.0** | `firebase` | `live` |

Every stage stays runnable with build flags (defaults in
`lib/core/app_config.dart`; with no flags: Firebase on Android, live prices):

```bash
flutter run                                                    # stage 5+: Firebase + live prices
flutter run --dart-define=BACKEND=sqlite                       # stage 4: no account, sqflite
flutter run --dart-define=BACKEND=memory                       # stages 2–3: memory + live prices
flutter run --dart-define=BACKEND=memory --dart-define=PRICES=sample   # stage 1: sample data
```

## 2. One developer

Everything is built by one person, so there are no roles: work goes through
small batches of commits pushed straight to `main`. Items marked *if time*
are picked up only when a week finishes early.

## 3. Stages in detail

### Stage 1 — UI with sample data · Mon 2 Nov → Sun 22 Nov (≈ 30 h)
No backend, no network, **no sign-in screen**: the app opens on the dashboard
with the design's sample portfolio (633.669,38 ₺), so every screen can be
compared directly to the screenshots.

| # | Task | Stories |
|---|---|---|
| 1.2 | Bundle fonts (Newsreader, Hanken Grotesk) as assets; no runtime download | — |
| 1.3 | Shared widgets: buttons, input, card, segmented control, status chip, gain text, count-up, confirm sheet, toast, top bar | — |
| 1.4 | S2 without chart: header, unit switch, hero, gain card, allocation, holdings list, empty state (`SEED_SAMPLE=false`), FAB | US-2.1–2.3, 2.7–2.9 |
| 1.5 | S4 type + instrument pickers, crypto search; deposit form; cash path | EPIC 4 |
| 1.6 | S5 transaction form with live summary and all validation | US-5.1, 5.3, 5.4, 5.6 |
| 1.7 | S3 market + deposit variants (no chart), transaction list, edit/delete, delete holding | US-3.1, 3.3–3.7 |
| 1.8 | S6 Görünüm: default unit, theme (System/Açık/Koyu) | US-6.1, 6.2 |
| 1.9 | Widget tests: S5 validation, S2 empty vs sample | US-7.4 |

**First part (by 8 Nov):** fonts, shared widgets and the top half of the
dashboard (1.2–1.3, part of 1.4). The rest of this stage follows on 12–16 and
20–22 Nov.

**Demo at the end:** F1 (add a first holding) and F3 (sell, oversell blocked) on a phone.

### Stage 2 — Live prices · Mon 23 Nov → Tue 24 Nov (≈ 8 h)

| # | Task | Stories |
|---|---|---|
| 2.1 | Switch to `LivePriceRepository` (already written); verify all instrument keys on a phone | US-2.1 |
| 2.2 | Status chip: live / refreshing / stale / one failed; ↻ button + pull-to-refresh; failed-price lines on S2/S3 | US-2.4, 2.5 |
| 2.3 | S4 instrument list and S5 prefill use live prices | US-4.2, 5.2 (today) |
| 2.4 | Timeouts, retry once, never block the UI; unit tests with a fake `http.Client` | — |

### Stage 3 — Design documents, funds & stocks · Sun 1 Nov → Fri 27 Nov (≈ 18 h)

| # | Task |
|---|---|
| 3.1 | **Design documents** in `docs/reports/`: design justification (palette, typography, layout, accessibility, target user); user flow diagram; architecture & protocols (MVVM + Provider, repository interfaces, HTTP/JSON APIs, Firebase, sqflite). |
| 3.1b | **Figma:** wireframes, mockups (import from `docs/design/prototype/`) and a linked prototype with transitions; README with the Figma and document links. |
| 3.2 | Bug fixes from phone testing |
| 3.3 | **Funds & stocks** (from 12 Nov): fund/stock asset types; TEFAS and İş Yatırım price clients; fund search and ticker entry in S4 (US-4.5, 4.6, 7.7). Test TEFAS from a phone during stage 1 already. |

### Stage 4 — Local database · Sat 28 Nov → Thu 3 Dec (≈ 12 h)

| # | Task | Stories |
|---|---|---|
| 4.1 | sqflite schema v2: `holdings`, `transactions` tables (see `06-data-model.md`), migration from v1 | — |
| 4.2 | `SqlitePortfolioRepository implements PortfolioRepository` (same streams as in-memory) + tests | — |
| 4.3 | `LivePriceRepository` gets the db → last-known prices survive restarts | US-2.10 |
| 4.4 | `syncHistory()`: CoinGecko (crypto, PAXG→gold), Frankfurter (FX) into `price_history`; past-date prefill in S5 | US-7.2, 5.2 |
| 4.4b | *If time:* fund and stock history (TEFAS, İş Yatırım) into `price_history`; fund list cached in sqflite | US-7.7 |
| 4.5 | Offline states on S2/S5 ("Çevrimdışı", connectivity) | US-2.10 |
| 4.6 | Default `BACKEND=sqlite` | — |

**Demo:** close and reopen the app — data is still there; airplane mode — still works.

### Stage 5 — Firebase · Fri 4 Dec → Wed 9 Dec (≈ 13 h)
The Firebase implementations are already written (`FirebaseAuthRepository`,
`FirestorePortfolioRepository`, `FirestoreInflationRepository`,
`firestore.rules`); this stage wires and tests them.

| # | Task | Stories |
|---|---|---|
| 5.1 | Firebase project, `flutterfire configure`, Email + Google auth, Firestore, deploy rules, debug-key SHA-1 (`09-setup.md`) | US-7.1 |
| 5.2 | S1 sign in / sign up (forgot password + Google *if time*); AuthGate; sign-out and delete account in S6 | EPIC 1, US-6.5 |
| 5.3 | Default `BACKEND=firebase`; pending-sync marks from Firestore metadata | US-5.5 |
| 5.4 | *If time:* **import local data** on first sign-in: copy sqflite holdings/transactions to the account, then clear them | — |
| 5.5 | TÜFE: scheduled GitHub Action fetches EVDS monthly, commits `tufe.json` and writes `inflation/tufe`; S6 shows coverage | US-6.6, 6.3 |
| 5.6 | Shared price cache `prices/{day}` on; rules check with a second account | US-7.1 |

**Demo:** same account on a phone and an emulator, change on one appears on the other; airplane mode add → reconnect → syncs.

### Stage 6 — Charts & motion · Thu 10 Dec → Wed 16 Dec (≈ 6 h)

| # | Task | Stories |
|---|---|---|
| 6.1 | Chart series in `PortfolioViewModel`: daily value + net invested, per-day unit conversion, real restatement; memoised | US-2.6 |
| 6.2 | S2 value chart (Nominal/Reel, ranges); S3 price chart with buy/sell markers *if time* | US-2.6, 3.2 |
| 6.3 | Count-up totals, unit switch, refresh; the rest of the motion table, haptics and reduce-motion *if time* | US-7.3 |

Charts only need the price history from stage 4 — start 6.1 earlier if time allows.

### Stage 7 — Release · Thu 17 Dec → Sun 20 Dec (≈ 5 h)

| # | Task |
|---|---|
| 7.1 | Test on a phone and an emulator (and a friend's phone if possible): fresh install, airplane mode, slow network, second account |
| 7.2 | Dark theme + accessibility pass (labels, 48 dp targets, rows stack from text scale 1.5×) |
| 7.3 | App icon + splash (plain Android resources drawn by `tool/app_icon/generate.py`, no extra package), version 1.0.0, release signing (keystore outside git) |
| 7.4 | README (description, screenshots, architecture, setup, tests), 2-min video |
| 7.5 | **Code freeze Sun 20 Dec**: tag `v1.0.0`, APK in a GitHub release |

## 4. Calendar view

```mermaid
gantt
  dateFormat YYYY-MM-DD
  axisFormat %d %b
  section Stages
  1 UI + sample data       :s1, 2026-11-02, 21d
  2 Live prices            :s2, 2026-11-23, 2d
  3 Design docs + funds    :s3, 2026-11-01, 27d
  4 Local database         :s4, 2026-11-28, 6d
  5 Firebase               :s5, 2026-12-04, 6d
  6 Charts + motion        :s6, 2026-12-10, 7d
  7 Release                :s7, 2026-12-17, 4d
  section Key dates
  First push               :milestone, 2026-11-02, 0d
  Code freeze v1.0.0       :milestone, 2026-12-20, 0d
```

## 5. Why this order works

- **Always demoable:** every stage ends with a working app; nothing waits on
  Firebase to be visible.
- **Low risk:** UI and logic are proven before any backend exists; swapping a
  repository never touches screens. Firebase code is already written, so
  stage 5 is wiring and testing, not discovery.
- **Clear architecture:** coding against an interface and swapping memory →
  sqflite → Firestore shows the MVVM and repository pattern at work.

## 6. Weekly rhythm

- **Monday:** pick the stage's stories (GitHub Issues, labels `stage:N`, `epic:*`, `priority:M/S/C`).
- **Thursday:** check progress against the stage dates, re-plan the week.
- **Every push:** format, analyze and tests pass locally first; UI changes tried on a phone.

## 7. Definition of done (per story)

- Matches the design screenshot (light + dark) and handoff copy.
- All states in the story's AC handled (loading, empty, error, offline).
- Logic in a ViewModel / domain class / repository, not in the widget; tests for new logic.
- `dart format`, `flutter analyze`, `flutter test` pass.
- Tried on a real phone.

## 8. What "production-ready" means for v1.0.0

1. Every Must story done and matching the design.
2. Calculations unit-tested; every validation rule enforced.
3. Works offline and through API outages; never shows a nominal number labelled "real".
4. Firestore rules deployed and verified with a second account; no secrets in the repo.
5. No `PlaceholderScreen` or debug code left; format, analyze and tests pass.
6. Icon, version 1.0.0, release-signed APK, README with screenshots, 2-min video.
7. Cold start to dashboard < 2 s with cache; smooth scrolling on a mid-range phone.

## 9. Risks

| Risk | Mitigation |
|---|---|
| Figma work takes longer than planned | Mockups already exist (Claude Design); import them instead of redrawing; wireframes stay simple greyscale |
| Firebase stage overruns | Implementations already exist; stage 6 has slack; charts can move into stage 4–5 |
| Truncgil (unofficial) down | sqflite last-known + shared `prices/{day}` |
| CoinGecko rate limit in history sync | One batched live call; history fetched once then appended |
| TEFAS / İş Yatırım (unofficial) block phone requests | Test from a phone in stage 1; daily prices cached; Yahoo fallback for stocks; worst case keep funds/stocks with manually entered prices |
| One developer: illness, other commitments | *If time* items absorb slips; push smaller batches rather than skip weeks |
| Google sign-in fails (SHA-1) | Google is *if time*; email login is the main path |

## 10. Cut list (if behind, drop in this order)

Already out: home widgets, family portfolio. Already *if time*: Google sign-in
and password reset, S3 price chart, motion details and reduce-motion, fund &
stock history, local-data import. If still behind:

1. US-5.2 past-date price prefill
2. Fund search (keep a fixed fund list)
3. US-6.4 change password
4. Motion beyond the unit switch
