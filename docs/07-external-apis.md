# External APIs

All free. None needs a key except TCMB EVDS, which only the monthly GitHub Action uses.

## Timeouts and retry

Every price request (Truncgil, CoinGecko, Yahoo, Frankfurter, İş Yatırım) goes
through `getWithRetry`, TEFAS's POST requests through `postJsonWithRetry`
(`lib/data/remote/http_retry.dart`): **8 s per attempt and one retry after 1 s**
on timeouts, network errors and 5xx answers, so a dead source holds ↻ for about
17 s at most. Any other status, a 429 included, fails at once and the app falls
back to the last known prices.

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
- ⚠️ The server can announce a longer body than it sends and close early, so the
  body arrives cut short: sometimes only the final `}` is missing, sometimes
  part of the last entry. The client keeps the bytes received
  (`keepPartialBody`) and `TruncgilApi.decodeFeed` drops the cut-off last
  entry; the keys we use arrive before the cut. A body with no complete entry
  still fails.
- Snapshot only, **no history**.

## CoinGecko — crypto in ₺

Client: `CoinGeckoApi`. Free public tier (rate-limited, ~5–15 calls/min; no key).

Observed in testing: on a Turkish mobile network the connection to CoinGecko
was reset, while the API was reachable from other networks. BtcTurk was reset
the same way. Live crypto prices then come from Yahoo Finance (below); price
history still needs CoinGecko.

- Live: `GET https://api.coingecko.com/api/v3/simple/price?ids=bitcoin,ethereum&vs_currencies=try`
  → `{"bitcoin":{"try":4190673},"ethereum":{"try":123592}}`
- History: `GET /coins/{id}/market_chart?vs_currency=try&days=365&interval=daily`
  → `{"prices": [[<ms>, <price>], ...]}`. Free tier is capped at **365 days**.
- Gold history trick: `pax-gold` (PAXG, 1 token = 1 troy oz) in ₺ ÷ 31.1035 ≈
  gram gold; rescale so the last point equals Truncgil's `GRA`. Coins: gram
  history × (coin price / gram price) today.

## Yahoo Finance — crypto fallback

Client: `YahooCryptoApi`. Unofficial chart endpoint, no key; send a browser
`User-Agent`. Used only for coins CoinGecko didn't return.

- `GET https://query1.finance.yahoo.com/v8/finance/chart/BTC-USD?range=1d&interval=1d`
  → `{"chart":{"result":[{"meta":{"regularMarketPrice":61377.88,"currency":"USD", …}}]}}`.
  One call per coin (`<SYMBOL>-USD`) plus `USDTRY=X`; ₺ price = USD price × USD/TRY.
- An unknown symbol gives `"result": null`; that coin stays failed. Without
  USD/TRY every coin fails and the app falls back to the last known prices.

## TEFAS — investment funds

Unofficial JSON endpoints of the official fund platform (client: `TefasApi`,
US-4.5, 7.7). Send `Content-Type: application/json`, `Referer` and
`Origin: https://www.tefas.gov.tr` and a `User-Agent` (verified 22.10.2026).

- Prices: `POST https://www.tefas.gov.tr/api/funds/fonFiyatBilgiGetir`
  body `{"fonKodu":"KLU","dil":"TR","periyod":1}` (periyod = months: 1, 3, 6, 12, 36, 60)
  → `{"resultList":[{"fonKodu":"KLU","fonUnvan":"…","tarih":"2026-10-22","fiyat":5.139677}, …]}`.
  One row per business day — the same call gives the latest price and the history.
- Fund list (for search): `POST https://www.tefas.gov.tr/api/funds/fonGetiriBazliBilgiGetir`
  body `{"dil":"TR","fonTipi":"YAT","islem":1, …}` → all ~1,000 funds with code,
  name and category. Cached for a day (`LiveListedCatalog`, sqflite
  `fund_catalog`); when TEFAS can't be reached an older list is used.
- History: the same price call with the shortest `periyod` that reaches back
  to the first missing day, up to 60 months (`syncHistory`).
- ⚠️ Today's row may have `fiyat: 0` until the fund publishes — it is skipped
  and the previous day used. The site has bot protection on its pages; these
  endpoints answer plain requests, also from a phone.

## İş Yatırım — Borsa İstanbul daily closes

`GET https://www.isyatirim.com.tr/_layouts/15/Isyatirim.Website/Common/Data.aspx/HisseTekil?hisse=ASELS&startdate=13-10-2026&enddate=21-10-2026`
(client: `StockApi`, US-4.6, 7.7) → `{"ok":true,"value":[{"HGDG_TARIH":"21-10-2026","HGDG_KAPANIS":345.75, …}]}`.

- Daily **closing** prices (previous session, not intraday); max ~1,400 rows per
  call, so history is fetched in ≤ 2-year chunks, oldest first.
- The latest price is the last close of the past 14 days (long enough for a
  bayram holiday plus weekends).
- No ticker list: S4 validates a ticker by fetching its last close; no close
  means "Bulunamadı". Unofficial; there is no second source, so a failure
  falls back like any other (last known price, shared cache).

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

1. Runs the parser tests (`python -m unittest discover -s tool/tufe`).
2. Fetches the series with the `EVDS_API_KEY` repository secret
   (`tool/tufe/update_tufe.py fetch`).
3. Commits the updated `assets/data/tufe.json` if a month was added.
4. Writes `inflation/tufe` in Firestore with the `FIREBASE_SERVICE_ACCOUNT`
   secret (a service account bypasses the rules, which block all writes from
   the app). Without that secret the step is skipped with a notice and the
   app keeps using the bundled file.

```
GET https://evds3.tcmb.gov.tr/igmevdsms-dis/series=TP.GENENDEKS.T1&startDate=01-01-2020&endDate=31-12-2100&type=json
key: <EVDS_API_KEY>          # a header, so the key never shows up in a URL or log
```

```jsonc
{ "totalCount": 81,
  "items": [ { "Tarih": "2020-1", "TP_GENENDEKS_T1": "446.45", "UNIXTIME": { "$numberLong": "1577826000" } },
             ...,
             { "Tarih": "2026-9", "TP_GENENDEKS_T1": null, ... } ] }   // not published yet
```

The parser takes `YYYY-M`, `YYYY-MM` and `MM-YYYY` dates and values as
strings or numbers, skips null months and keeps months from Jan 2020 on.
`EVDS_URL` overrides the base URL if EVDS moves again.

If EVDS is down or the response looks wrong (no items, a value that is not a
positive number, a month the file already has missing), the run fails and
GitHub emails the repo owner; the file and Firestore keep the last good data.
See `docs/06-data-model.md`.

## Etiquette

- Refresh live prices at most every few minutes while the app is open.
- History: fetched once per instrument, then only the missing days, at most
  once a day; it's stored in sqflite.
- Every successful live fetch is merged into Firestore `prices/{today}` so other
  users can fall back to it.
