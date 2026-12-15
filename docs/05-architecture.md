# Architecture

**Pattern:** MVVM with **Provider** (`ChangeNotifier`) and the **repository
pattern**: ViewModels depend on repository *interfaces*; the implementation
behind each one grows stage by stage (`08-roadmap.md`).
**Cloud (stage 5+):** Firebase Auth + Cloud Firestore. **Local:** sqflite
(stage 4+) + SharedPreferences. **Charts:** fl_chart.

## Repositories per stage

| Interface | Stage 1–3 | Stage 4 | Stage 5+ |
|---|---|---|---|
| `PortfolioRepository` | `InMemoryPortfolioRepository` (sample seed) | `SqlitePortfolioRepository` *(to write)* | `FirestorePortfolioRepository` |
| `PriceRepository` | `SamplePriceRepository` (stage 1) → `LivePriceRepository` (stage 2, memory cache) | `LivePriceRepository` + sqflite cache/history | + shared Firestore cache |
| `InflationRepository` | `AssetInflationRepository` (`assets/data/tufe.json`, official TCMB series) | same | `FirestoreInflationRepository` (read-only; written by the monthly GitHub Action) |
| `AuthRepository` | `LocalAuthRepository` (one local user, no S1) | same | `FirebaseAuthRepository` |

Chosen in `lib/app.dart` from `AppConfig` (`lib/core/app_config.dart`), set with
`--dart-define=BACKEND=memory|sqlite|firebase` and `--dart-define=PRICES=sample|live`.

> The design handoff suggests Riverpod/Bloc slices; we use Provider,
> which is lighter for an app of this size. The slices map 1:1 to the
> ViewModels below.

## Layers

```mermaid
flowchart TB
  subgraph View["View (lib/ui/**/*_screen.dart)"]
    S1[AuthScreen] ; S2[DashboardScreen] ; S3[HoldingDetailScreen]
    S4[AddHoldingScreen / DepositFormScreen] ; S5[TransactionFormScreen] ; S6[SettingsScreen]
  end
  subgraph VM["ViewModel (ChangeNotifier)"]
    SVM[SessionViewModel] ; PVM[PortfolioViewModel] ; PrefVM[PreferencesViewModel]
    AVM[AuthViewModel] ; AHVM[AddHoldingViewModel] ; DFVM[DepositFormViewModel]
    TFVM[TransactionFormViewModel]
  end
  subgraph Domain["Domain (pure Dart, unit-tested)"]
    Calc[PortfolioCalculator] ; Models[Holding / PortfolioTransaction / TufeSeries / PriceSnapshot / Instrument]
  end
  subgraph Data["Data (repositories)"]
    AR[AuthRepository] ; PR[PortfolioRepository] ; PrR[PriceRepository] ; IR[InflationRepository] ; SR[SettingsRepository]
  end
  subgraph Sources
    FA[(Firebase Auth)] ; FS[(Firestore)] ; SQL[(sqflite)] ; SP[(SharedPreferences)] ; API[[Truncgil · CoinGecko · Frankfurter]]
  end
  View -->|watch / call| VM
  VM --> Domain
  VM --> Data
  AR --> FA & FS
  PR --> FS
  IR --> FS
  PrR --> API & SQL & FS
  SR --> SP
```

Rules of thumb:
- **Views** only render ViewModel state and forward user input. No Firebase, no maths.
- **ViewModels** hold UI state, call repositories, and use `PortfolioCalculator` for numbers.
- **Domain** has no Flutter/Firebase imports, so it is unit-testable.
- **Repositories** are the only classes that talk to Firebase, HTTP or sqflite.

## ViewModels

| ViewModel | Scope | Responsibility |
|---|---|---|
| `SessionViewModel` | app | Current user (local user before stage 5). Drives AuthGate (S1 vs S2). |
| `PreferencesViewModel` | app | Display unit, theme mode, chart range/mode (persisted). |
| `PortfolioViewModel` | per signed-in user | Streams holdings, transactions, TÜFE; loads cached + live prices; connectivity; computes `results` per holding and `summary` (spec §8); `realGainOf(id)`, `hasPrices`, `priceFailed(h)`, `lastPriceAt(h)`, `failedHoldingCount`, `deleteHolding(id)`, `valueSeries(range, unit, real:)` and `priceSeries(holding, range)` (S2 and S3 chart series, memoised; maths in `domain/services/value_series.dart` and `price_series.dart`). Read by S2, S3, S4, S6. |
| `AuthViewModel` | S1 | Mode, fields, validation, sign-in/up/reset/Google, error copy. |
| `AddHoldingViewModel` | S4 | Step, chosen type, crypto search. |
| `DepositFormViewModel` | S4 deposit / S3 edit | Fields, validation, live maturity summary, save. |
| `TransactionFormViewModel` | S5 | Fields, price prefill, Turkish number parsing, live summary, all validation rules, offline-safe save, delete. |

## Provider wiring (`lib/app.dart`)

```
MultiProvider
 ├─ AppDatabase, AuthRepository, PortfolioRepository, InflationRepository, PriceRepository  (Provider)
 ├─ PreferencesViewModel, SessionViewModel                                                 (ChangeNotifierProvider)
 └─ _SessionScope
     └─ ChangeNotifierProvider<PortfolioViewModel>(key: uid)   ← only when signed in
         └─ MaterialApp (theme, tr-TR, routes)
             └─ each route wraps its screen in ChangeNotifierProvider<ScreenViewModel>
```

Keying `PortfolioViewModel` by uid means signing out/in disposes all user
state and resets navigation.

## Navigation

Named routes in `lib/core/routing/routes.dart`; built in `_MaterialApp._route`.

| Route | Screen | Argument |
|---|---|---|
| `/` | S2 Dashboard (S1 when signed out) | — |
| `/holding` | S3 | `String holdingId` or `HoldingDetailArgs(holdingId, flashTransactionId:)` |
| `/add` | S4 | — |
| `/deposit` | Deposit form | `DepositHolding?` (edit) |
| `/transaction` | S5 | `TransactionFormArgs` |
| `/settings` | S6 | — |

S4 uses `pushReplacementNamed` into S5 / deposit form. After a save or delete,
S5 always lands on S3 of the holding over S2 (`pushNamedAndRemoveUntil`), whether
it was opened from S3 or S4: `TransactionFormViewModel.save()` returns
`({holdingId, transactionId})?` and S3 flashes that row. A new deposit replaces
the deposit form with S3 of the new holding; editing a deposit pops back to S3.

## Offline strategy

| Data | Offline source | Sync |
|---|---|---|
| Holdings, transactions | Firestore offline persistence (default on mobile) | Automatic; `hasPendingWrites` → `pendingSync` flag |
| TÜFE | Firestore cache | Automatic |
| Latest prices | sqflite `price_latest` | Written after every successful fetch |
| Price history | sqflite `price_history` | `PriceRepository.syncHistory()` (TODO US-7.2) |
| Preferences | SharedPreferences | Local only |

Writes are **not awaited** in form ViewModels: offline, Firestore resolves the
future only after reconnecting, but the local cache (and therefore the UI)
updates immediately. A new transaction gets its id from
`PortfolioRepository.newTransactionId(uid)` first, so S5 knows it without
waiting for the write.

## Price pipeline

```mermaid
sequenceDiagram
  participant VM as PortfolioViewModel
  participant PR as PriceRepository
  participant SQL as sqflite
  participant API as Truncgil / CoinGecko
  participant FS as Firestore prices/{day}
  VM->>PR: loadCached()
  PR->>SQL: price_latest
  PR-->>VM: PriceSnapshot (instant)
  VM->>PR: refresh()
  PR->>API: fetch
  alt success
    PR->>SQL: save latest
    PR->>FS: merge today's shared cache
  else some failed
    PR->>FS: read today's shared cache
    PR->>SQL: last known
  end
  PR-->>VM: PriceSnapshot (failed set + lastKnownAt)
```

## Accessibility

- Screen-reader semantics live in the shared widgets (`lib/ui/shared/`):
  buttons expose a tap action and the button role, fields are named by their
  visible label, rows merge into one sentence, and a value that can't be
  computed reads "hesaplanamadı" instead of "—".
- Tap areas are at least 48 × 48 dp. `hit_slop.dart` enlarges the touch area
  without changing what is drawn.
- Large text: layouts hold at 1.3× and stack two-column rows from 1.5×
  (`largeTextScale` in `text_scale.dart`).
- Flutter's Android bridge does not pass the heading flag on to Android, so
  TalkBack can't jump between headings, although they are marked in the
  semantics tree.

## Folder structure

```
lib/
  main.dart                 Firebase init, open sqflite, runApp
  app.dart                  providers, theme, locale, routes
  firebase_options.dart     generated by flutterfire (Android; don't edit by hand)
  core/
    theme/                  design tokens → ThemeExtension, text helpers, motion
    format/                 tr-TR money / % / date formatting, number parsing
    routing/                route names
  domain/
    models/                 Instrument catalogue, Holding, PortfolioTransaction, TufeSeries, PriceSnapshot, DisplayUnit
    services/               PortfolioCalculator (spec §8)
  data/
    remote/                 Truncgil, CoinGecko, Frankfurter HTTP clients
    local/                  AppDatabase (sqflite)
    repositories/           Auth, Portfolio, Price, Inflation, Settings
  ui/
    shared/                 app-level ViewModels, shared widgets
    auth/ dashboard/ holding_detail/ add_holding/ transaction_form/ settings/
test/                       calculator + formatting tests
docs/                       this documentation + design handoff
firestore.rules             security rules
```

Suggested shared widgets to build first (used on many screens): segmented
control, primary/outlined button, labelled input, bordered card, status chip,
confirm bottom sheet, toast, count-up number, gain text.
