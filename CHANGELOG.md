# Changelog

## 1.0.0

First release, for Android.

### Portfolio
- One total for gold and silver, USD/EUR/GBP, crypto, TEFAS investment
  funds, Borsa İstanbul stocks, time deposits and Turkish lira cash.
- Every figure in ₺, US dollars or grams of gold; the choice is remembered.
- Nominal and real return after TÜFE inflation, for the portfolio and for
  each holding; real figures are shown as unavailable rather than guessed
  when inflation data does not cover a cash flow.
- Allocation by asset type and a holdings list grouped by type.

### Transactions and deposits
- Buys and sells with weighted average cost, realised and unrealised gain,
  fees and notes; selling more than held is blocked.
- Today's market price, or the stored price of a past date, filled in.
- Time deposits with interest accrued to date, value at maturity and days
  left.

### Charts
- Portfolio value against net invested over time, nominal or real, over
  1A, 3A, 6A, 1Y or all.
- Price history of each instrument with buys and sells marked.

### Prices and data
- Live prices from Truncgil, CoinGecko, TEFAS and İş Yatırım, with
  timeouts and one retry; history from CoinGecko, Frankfurter, TEFAS and
  İş Yatırım.
- Crypto prices from Yahoo Finance when CoinGecko can't be reached, as on
  some mobile networks.
- Last known prices, price history and the fund list stored on the device;
  a shared daily price cache in Firestore as a fallback when a source is
  down.
- Official TÜFE series from TCMB EVDS, updated every month by a scheduled
  GitHub Action.

### Accounts and sync
- Email and password accounts with password reset, and Google sign-in.
- Portfolio stored in Cloud Firestore, synced across devices and usable
  offline; changes made offline are marked until they sync.
- A portfolio kept on the device without an account moves into the account
  on the first sign-in.
- Sign out, and delete the account with all its data.
- Firestore security rules: each user reads and writes only their own data.

### App
- Light and dark theme, screen-reader labels, large text support and
  reduced motion.
- Count-up totals, row flash, toasts and haptics.
- App icon and splash screen; release builds signed with a release key.
