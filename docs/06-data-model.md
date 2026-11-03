# Data model

## Firestore

```
users/{uid}                         displayName, email, createdAt
users/{uid}/holdings/{holdingId}    kind: 'market' | 'deposit', instrumentId, createdAt
                                    deposit only: bank, principal, ratePct, startDate, termDays, note
users/{uid}/transactions/{txId}     holdingId, date, side: 'buy' | 'sell', quantity, price, fee, note, createdAt
prices/{YYYY-MM-DD}                 prices: {instrumentId: priceTRY}, updatedAt     (shared cache)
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

// inflation/tufe
{ "months": { "2024-01": 2139.47, "2024-02": 2212.21, "...": 0 }, "updatedAt": <ts> }
```

### Security rules (`firestore.rules`)

| Path | Read | Write |
|---|---|---|
| `users/{uid}/**` | owner | owner; transactions must have valid side, quantity > 0, price > 0, `YYYY-MM-DD` date, and an existing holding |
| `prices/{day}` | signed in | signed in, `day` must be a date, `prices` must be a map |
| `inflation/*` | signed in | nobody from the app (the GitHub Action uses a service account) |

Deploy with `firebase deploy --only firestore:rules`. Test with the Firestore
emulator or the Rules Playground in the console. The demo point for Q&A: a user
cannot read another user's portfolio, and nobody can change the inflation data
that every user's real return depends on.


### Seeding TÜFE

Real returns need monthly TÜFE values covering the period of the user's
transactions. Source: TCMB EVDS (free key) — series `TP.GENENDEKS.T1`
(2003 = 100, still updated). Paste the whole `months` map
into `inflation/tufe` in the console once. Any consistent
index base works, because only ratios are used.

## sqflite (`birikim.db`)

```sql
CREATE TABLE price_latest (
  instrument_id TEXT PRIMARY KEY,
  price_try     REAL NOT NULL,
  fetched_at    INTEGER NOT NULL      -- ms since epoch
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
- Cleared on sign-out.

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
| TRY | Türk lirası | cash | ₺ | fixed 1 |
| deposit | (pseudo id for deposits) | deposit | — | computed |

Ids are stored in Firestore — never rename one after release.
