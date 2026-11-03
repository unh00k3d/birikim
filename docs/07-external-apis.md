# External APIs

All free. None needs a key except TCMB EVDS (only for whoever seeds TÜFE).

## Truncgil — live gold & FX in ₺

`GET https://finans.truncgil.com/v4/today.json` (client: `TruncgilApi`)

```jsonc
{
  "Update_Date": "2026-10-21 23:20:01",
  "GRA":         { "Buying": 6593.07, "Selling": 6593.9, "Type": "Gold", "Name": "GRAMALTIN", "Change": 0.31 },
  "CEYREKALTIN": { "Buying": 10520.69, "Selling": 10761.15, ... },
  "USD":         { "Buying": 49.5927, "Selling": 49.6069, "Type": "Currency", ... },
  ...
}
```

- We use the **mid price** `(Buying + Selling) / 2`.
- Keys used: `GRA, CEYREKALTIN, YARIMALTIN, TAMALTIN, CUMHURIYETALTINI, YIA, GUMUS, USD, EUR, GBP` (verified live on 21.10.2026).
- **Unofficial**: send a `User-Agent`; expect occasional downtime → fallbacks in `PriceRepository`.
- Snapshot only, **no history**.

## CoinGecko — crypto in ₺

Client: `CoinGeckoApi`. Free public tier (rate-limited, ~5–15 calls/min; no key).

- Live: `GET https://api.coingecko.com/api/v3/simple/price?ids=bitcoin,ethereum&vs_currencies=try`
  → `{"bitcoin":{"try":4190673},"ethereum":{"try":123592}}`
- History: `GET /coins/{id}/market_chart?vs_currency=try&days=365&interval=daily`
  → `{"prices": [[<ms>, <price>], ...]}`. Free tier is capped at **365 days**.
- Gold history trick: `pax-gold` (PAXG, 1 token = 1 troy oz) in ₺ ÷ 31.1035 ≈
  gram gold; rescale so the last point equals Truncgil's `GRA`. Coins: gram
  history × (coin price / gram price) today.

## Frankfurter — FX history

`GET https://api.frankfurter.dev/v1/2025-10-21..2026-10-21?base=USD&symbols=TRY`
(client: `FrankfurterApi`) → `{"rates": {"2025-10-21": {"TRY": 41.9}, ...}}`.
ECB reference rates, business days only — carry the previous value forward on
weekends/holidays.

## TCMB EVDS — TÜFE (monthly GitHub Action)

<https://evds3.tcmb.gov.tr> → sign up → Profil → API Anahtarı.
Series `TP.GENENDEKS.T1` (CPI, 2003 = 100, monthly). The app does **not** call
EVDS: the key must not ship in the APK. Instead a scheduled GitHub Action,
`.github/workflows/tufe.yml`, runs on the 5th and 10th of every month (TÜİK
publishes around the 3rd) and on demand:

1. Fetches the series with the `EVDS_API_KEY` repository secret.
2. Commits the updated `assets/data/tufe.json` if a month was added.
3. From stage 5, writes `inflation/tufe` in Firestore with the
   `FIREBASE_SERVICE_ACCOUNT` secret (a service account bypasses the rules,
   which block all writes from the app).

If EVDS is down or the response looks wrong, the run fails and GitHub emails
the repo owner; the app keeps the last good data. Check the exact endpoint and
response format when writing the workflow (EVDS has changed its API before).
See `docs/06-data-model.md`.

## Etiquette

- Refresh live prices at most every few minutes while the app is open.
- History: fetch once per instrument, then only append; it's stored in sqflite.
- Every successful live fetch is merged into Firestore `prices/{today}` so other
  users can fall back to it.
