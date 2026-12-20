# Data model

Where data lives depends on the stage (`08-roadmap.md`): memory (stages 1–3) →
sqflite (stage 4) → Firestore (stage 5+). The shapes below are the same in all
of them.

## Firestore

```
users/{uid}                         displayName, email, createdAt
users/{uid}/holdings/{holdingId}    kind: 'market' | 'deposit', instrumentId, createdAt
                                    market only: title (optional; fund or stock name)
                                    deposit only: bank, principal, ratePct, startDate, termDays, note
users/{uid}/transactions/{txId}     holdingId, date, side: 'buy' | 'sell', quantity, price, fee, note, createdAt
prices/{YYYY-MM-DD}                 prices: {instrumentId: priceTRY}, days: {instrumentId: 'YYYY-MM-DD'}, updatedAt
                                    (shared cache; days only for funds and stocks)
inflation/tufe                      months: {'YYYY-MM': index}, updatedAt           (written by the monthly GitHub Action)
```

**Conventions**
- Dates are `YYYY-MM-DD` strings (no time-zone surprises); months are `YYYY-MM`.
- Money is stored in ₺ as `double`; quantities as `double`.
- Transactions are a **flat** collection with a `holdingId` field, so the app
  needs one listener for all transactions instead of one per holding.
- One market holding per instrument (enforced in the UI: S4 reuses an existing
  holding). Each deposit is its own holding.
- `createdAt` is a server timestamp; it orders same-day transactions (spec §8.1).
- Transaction ids are generated on the device (`newTransactionId`), also
  offline, and the document is written with `.doc(id).set`, not `.add`.

**Examples**

```jsonc
// users/abc/holdings/h1
{ "kind": "market", "instrumentId": "ceyrek", "createdAt": <ts> }

// users/abc/holdings/h5
{ "kind": "deposit", "instrumentId": "deposit", "bank": "Akbank", "principal": 150000,
  "ratePct": 42, "startDate": "2026-08-15", "termDays": 92, "note": "", "createdAt": <ts> }

// users/abc/transactions/t1
{ "holdingId": "h1", "date": "2025-03-12", "side": "buy", "quantity": 4,
  "price": 5650, "fee": 0, "note": "Kuyumcu", "createdAt": <ts> }

// prices/2026-11-27 (merged by every signed-in user who fetched prices that day)
{ "prices": { "ceyrek": 10480, "USD": 34.5, "fund:AFT": 1.234567 },
  "days": { "fund:AFT": "2026-11-26" }, "updatedAt": <ts> }

// inflation/tufe
{ "months": { "2024-01": 2139.47, "2024-02": 2212.21, "...": 0 }, "updatedAt": <ts> }
```

### Security rules (`firestore.rules`)

| Path | Read | Write |
|---|---|---|
| `users/{uid}/**` | owner | owner; only the fields above. Holdings: `kind` market or deposit, deposit terms typed and positive. Transactions: valid side, quantity > 0, price > 0, fee ≥ 0, `YYYY-MM-DD` date, an existing holding. `createdAt` is the server time on create and never changes |
| `prices/{day}` | signed in | signed in; `day` a date within a day of the server's date; only `prices` (a map of 1–1000 entries), `days` and `updatedAt` = server time; never deleted |
| `inflation/*` | signed in | nobody from the app (the GitHub Action uses a service account) |

Deploy with `firebase deploy --only firestore:rules`. Check changes with the
Firestore emulator (`firebase emulators:exec --only firestore`) or the Rules
Playground in the console: the app's own payloads pass, a second account
can't read or write another user's portfolio, and nobody can change the
inflation data that every user's real return depends on.

Rules can't check every value inside a map, so the app checks the shared
price cache again when it reads it (`SharedPriceCache.decode`): unknown ids
and anything that is not a positive price are dropped. The cache is only a
fallback when a price API fails.


### TÜFE data

`assets/data/tufe.json` bundles the official TCMB EVDS series
`TP.GENENDEKS.T1` (2003 = 100) from Jan 2020 to Aug 2026; stages 1–4 read it
directly. The monthly GitHub Action (`.github/workflows/tufe.yml`, see
`07-external-apis.md`) keeps the file current and, from stage 5, also writes
`inflation/tufe`. Only ratios are used, so the index
base doesn't matter.

## sqflite (`birikim.db`)

Schema version **4** (`AppDatabase.version`). Upgrades only add tables and
columns, so cached prices survive them:

| Version | Adds |
|---|---|
| v1 | `price_latest`, `price_history` |
| v2 | `holdings`, `transactions` (the portfolio of the sqflite backend) |
| v3 | `price_latest.price_day`: the day a fund or stock price is for |
| v4 | `fund_catalog`: the TEFAS fund list for S4's search |

Portfolio tables used by `SqlitePortfolioRepository`:

```sql
CREATE TABLE holdings (
  id            TEXT PRIMARY KEY,
  kind          TEXT NOT NULL,          -- 'market' | 'deposit'
  instrument_id TEXT NOT NULL,
  title         TEXT,                   -- fund or company name (funds, stocks)
  bank TEXT, principal REAL, rate_pct REAL, start_date TEXT, term_days INTEGER, note TEXT,
  created_at    INTEGER NOT NULL        -- ms since epoch
);

CREATE TABLE transactions (
  id          TEXT PRIMARY KEY,
  holding_id  TEXT NOT NULL REFERENCES holdings(id) ON DELETE CASCADE,
  date        TEXT NOT NULL,            -- YYYY-MM-DD
  side        TEXT NOT NULL,            -- 'buy' | 'sell'
  quantity    REAL NOT NULL,
  price       REAL NOT NULL,
  fee         REAL NOT NULL DEFAULT 0,
  note        TEXT NOT NULL DEFAULT '',
  created_at  INTEGER NOT NULL
);
CREATE INDEX transactions_holding ON transactions(holding_id);
```

With the Firebase backend these rows are imported into the account on the
first sign-in and then cleared; afterwards sqflite only holds prices and the
fund list. Price tables (with the memory backend the last prices are kept in
memory):

```sql
CREATE TABLE price_latest (
  instrument_id TEXT PRIMARY KEY,
  price_try     REAL NOT NULL,
  fetched_at    INTEGER NOT NULL,     -- ms since epoch
  price_day     TEXT                  -- YYYY-MM-DD, funds and stocks only
);

CREATE TABLE price_history (
  instrument_id TEXT NOT NULL,
  day           TEXT NOT NULL,        -- YYYY-MM-DD
  price_try     REAL NOT NULL,
  PRIMARY KEY (instrument_id, day)
);
```

- `price_latest` — shown instantly at startup and whenever offline or an API fails.
- `price_history` — daily ₺ prices for charts (S2 value chart, S3 price chart)
  and for pre-filling the price of past-dated transactions.
- Prices are not personal, so they are kept on sign-out.

```sql
CREATE TABLE fund_catalog (
  code       TEXT PRIMARY KEY,
  name       TEXT NOT NULL,
  category   TEXT NOT NULL DEFAULT '',
  fetched_at INTEGER NOT NULL         -- ms since epoch
);
```

## SharedPreferences

| Key | Values |
|---|---|
| `unit` | `TRY` · `USD` · `XAU` |
| `themeMode` | `system` · `light` · `dark` |
| `chartRange` | `1A` · `3A` · `6A` · `1Y` · `Tümü` |
| `chartReal` | bool |

## Instrument catalogue (`lib/domain/models/instrument.dart`)

| id | Name | Type | Unit | Source key |
|---|---|---|---|---|
| gram | Gram altın | gold | gram | Truncgil `GRA` |
| ceyrek | Çeyrek altın | gold | adet (whole) | `CEYREKALTIN` |
| yarim | Yarım altın | gold | adet (whole) | `YARIMALTIN` |
| tam | Tam altın | gold | adet (whole) | `TAMALTIN` |
| cumhuriyet | Cumhuriyet altını | gold | adet (whole) | `CUMHURIYETALTINI` |
| bilezik | 22 ayar bilezik | gold | gram | `YIA` |
| gumus | Gram gümüş | gold | gram | `GUMUS` |
| USD / EUR / GBP | Döviz | fx | currency | `USD` / `EUR` / `GBP` |
| BTC, ETH, USDT, SOL, XRP, AVAX | Kripto | crypto | coin (8 decimals) | CoinGecko `bitcoin`, `ethereum`, `tether`, `solana`, `ripple`, `avalanche-2` |
| `fund:<CODE>` (e.g. `fund:KLU`) | any TEFAS fund | fund | pay (4 decimals) | TEFAS `fonKodu` |
| `stock:<TICKER>` (e.g. `stock:ASELS`) | any BIST share | stock | adet (whole) | İş Yatırım `hisse` |
| TRY | Türk lirası | cash | ₺ | fixed 1 |
| deposit | (pseudo id for deposits) | deposit | — | computed |

Ids are stored in Firestore — never rename one after release. Funds and stocks
are not in the fixed list: `instrumentById` builds them from the prefixed id,
and their display name (fund title) is stored on the holding. The TEFAS fund
list used for search is cached for a day (in memory with the memory
backend, in the sqflite table `fund_catalog` otherwise).
