# Birikim — Functional Specification (design handoff)

This document describes **what the app does**: screens, the information each
screen must present, user actions, flows, states and rules. It is the source of
truth for **behaviour and calculations**; `docs/design/design-handoff.md` is the
source of truth for **look, layout, copy and motion**.

> **Changes agreed after design** (see handoff "Deviations"):
> - Dark theme added (Settings › Görünüm): a "Tema" segmented control, Sistem / Açık / Koyu.
> - Pull-to-refresh **and** the ↻ button.
> - TL cash goes from S4 straight to S5 ("Nakit ekle").
> - Home-screen widgets were designed but are a **stretch goal** (US-8.1).
> - Sample çeyrek price in F1 is 5.650 ₺ in the mock (not 4.150 ₺).
> - Investment funds (TEFAS) and Borsa İstanbul stocks added as asset types.

---

## 1. Product summary

**Name:** Birikim
**Tagline (TR):** Kişisel birikim ve enflasyon takip uygulaması

Birikim brings together savings held across different asset types — gold,
foreign currency, crypto, investment funds, stocks, bank deposits and Turkish
lira cash — into a single
portfolio, valued at live market prices. Beyond the nominal total, it answers
the question a bank app never does: **did my savings actually beat inflation?**

**Core ideas the design must make obvious:**

1. **One total** for everything the user owns.
2. That total can be **expressed in three units**: Turkish lira (₺), US dollar
   ($), or grams of gold. Switching the unit re-expresses every figure in the
   app, not just the headline.
3. Every gain is shown **twice**: nominal (what the number says) and **real**
   (after Turkish inflation, TÜFE). The gap between the two is the insight.

**Platform:** Android phone (primary; iOS-capable, Flutter).
**Language:** Turkish user interface. Numbers, currency and dates formatted for
the `tr-TR` locale (e.g. `598.000,00 ₺`, `20.10.2026`).

---

## 2. Target user

An individual in Turkey who keeps savings spread across several stores of
value — typically some gold (often in physical coin form), some dollars or
euros, possibly a time deposit and a bit of crypto — and has no single place to
see the total or judge whether it is keeping up with inflation.

They are not a professional investor. They know what *gram altın*, *çeyrek*
and *vadeli mevduat* are, but they should not need to understand financial
jargon to use the app.

---

## 3. Asset types

Each holding belongs to one asset type. The type determines which fields are
needed and how the holding is valued.

| Type | Instruments the user can pick | How it is valued |
|---|---|---|
| **Gold & precious metals** | Gram altın, Çeyrek altın, Yarım altın, Tam altın, Cumhuriyet altını, 22 ayar bilezik (per gram), Gram gümüş | Live market price per unit |
| **Foreign currency** | USD, EUR, GBP | Live exchange rate to ₺ |
| **Crypto** | A curated list (e.g. BTC, ETH, USDT, SOL, …) | Live price in ₺ |
| **Investment funds (yatırım fonu)** | Any TEFAS fund, found by code or name (e.g. KLU, AFT) | Daily fund price (NAV) from TEFAS, published once per business day |
| **Stocks (hisse senedi)** | Any Borsa İstanbul share, by ticker (e.g. ASELS, THYAO) | Daily closing price (previous session) |
| **Bank deposit (vadeli mevduat)** | One holding per deposit | Calculated from its terms (see §8.4) — no market price |
| **Turkish lira cash** | ₺ | Always 1 ₺ per unit |

- The **unit** of quantity differs by type and must always be visible next to a
  quantity: *adet* (pieces) for coins, *gram* for gram gold / bilezik / silver,
  currency units for FX, coin units for crypto, *pay* (units) for funds,
  *adet* (shares) for stocks, ₺ for cash.
- Funds and stocks are not a fixed list: the user searches by code/ticker
  and the instrument is identified as `fund:KLU` / `stock:ASELS`.
- Fund and stock prices change **once per business day**. Their price is
  only "stale" when it is older than the last business day (weekends and
  holidays are normal), and the price date is shown next to the price.
- A user can hold **at most one holding per instrument** (e.g. one "Çeyrek
  altın" holding that accumulates all çeyrek purchases). Bank deposits are the
  exception — each deposit is its own holding.


---

## 4. Screen inventory

| # | Screen | Purpose |
|---|---|---|
| S1 | Welcome / Sign in / Sign up | Authentication |
| S2 | Dashboard (home) | Total wealth, returns, allocation, history, list of holdings |
| S3 | Holding detail | Everything about one holding and its transactions |
| S4 | Add holding | Choose an asset type + instrument (or enter deposit terms) |
| S5 | Add / edit transaction | Record a buy or sell |
| S6 | Settings | Preferences, account, data (incl. inflation data coverage) |

Supporting surfaces (sheet, dialog or page — designer's choice):

- **Unit switcher** (₺ / $ / gram altın) — reachable from the dashboard at all times.
- **Confirmation** for destructive actions (delete transaction, delete holding,
  sign out, delete account).

### Navigation map

```
S1 Sign in ──(success)──▶ S2 Dashboard
                            ├─▶ S3 Holding detail ──▶ S5 Add/edit transaction
                            │                      └─▶ (edit / delete holding)
                            ├─▶ S4 Add holding ──▶ S5 Add first transaction ──▶ S3
                            └─▶ S6 Settings
```

- S2 is the root. Sign-out returns to S1.
- A returning, signed-in user opens straight into S2.

---

## 5. Screens in detail

### S1 — Welcome / Sign in / Sign up

**Purpose:** get the user into their own account so their data syncs across
devices.

**Functions:**
- Sign in with **email + password**.
- Sign in with **Google** (needs the build machine's SHA-1 in Firebase, see
  `docs/09-setup.md`; `--dart-define=GOOGLE_SIGN_IN=false` hides it).
- **Create account** (email, password, password confirmation, display name).
- **Forgot password** → sends a reset email; confirms that it was sent.
- A short statement of what the app does (one or two lines) for first-time users.

**Validation & errors:**
- Email format; password ≥ 6 characters; confirmation must match.
- Clear messages for: wrong password, no account with this email, email
  already in use, no internet connection, too many attempts.

---

### S2 — Dashboard (home)

**Purpose:** answer at a glance "how much do I have, and is it really growing?"

**Information it must present:**

1. **Total portfolio value** in the selected unit (₺ / $ / gram altın).
2. **Total gain, nominal** — amount and % — relative to net amount invested.
3. **Total gain, real** — amount and % after TÜFE inflation (see §8.3).
   - If inflation data does not cover the period, real figures show as
     **"unavailable"** with a short reason — never a nominal number in its place.
4. **Unit switcher:** ₺ / $ / gram altın. Changing it re-expresses *every*
   monetary figure on the dashboard (total, gains, chart, holdings list). The
   selection persists across app launches.
5. **Allocation breakdown** — share of the total held in each asset type
   (gold, FX, crypto, funds, stocks, deposit, cash), as amount and %.
6. **Value over time** — the portfolio's total value by day, in the selected
   unit, with selectable ranges (1A, 3A, 6A, 1Y, Tümü; the choice is
   remembered). Days are valued from the stored daily price history.
   - Alongside it, the **net amount invested** over the same period, so the
     gap between "what I put in" and "what it's worth" is visible.
   - Toggle **Nominal / Reel**: the real curve restates the value into
     today's money with TÜFE (§8.3).
7. **Holdings list** — every holding with: name, quantity + unit, current
   value (selected unit), gain/loss amount and %. Sortable or grouped by type
   (designer's choice). Tapping opens S3.
8. **Price freshness:** the time prices were last updated ("Fiyatlar: 14:02").

**Actions:**
- Switch unit.
- Pull / tap to **refresh prices**.
- **Add holding** → S4.
- Open a holding → S3.
- Open Settings → S6.

**States:**

| State | What happens |
|---|---|
| **Empty** (no holdings yet) | Explain what the app does and invite the user to add their first holding. No zero-filled charts. |
| **Loading prices** | Show last known values while fetching; indicate that a refresh is in progress. |
| **Offline** | Everything still works from cached data; a persistent, non-blocking indicator says the device is offline and shows the price timestamp. |
| **Prices stale** (> 24 h old) | Values still shown, flagged as stale with the "as of" time. |
| **A single price failed** | Only the affected holdings are flagged; the rest of the dashboard is unaffected. |
| **Real return unavailable** | Real figures show "unavailable" + reason (e.g. "Enflasyon verisi Eylül 2026'ya kadar mevcut"). |

---

### S3 — Holding detail

**Purpose:** everything about one holding.

**Information:**
- Instrument name and type.
- **Quantity held** + unit.
- **Current unit price** (in ₺) and its timestamp.
- **Current value** in the selected unit.
- **Average cost** per unit (₺).
- **Total invested** (cost basis of what's still held).
- **Unrealised gain/loss** — amount and %.
- **Realised gain/loss** from past sells (if any).
- **Real gain** for this holding (after TÜFE), or "unavailable".
- **Price history** of the instrument over a selectable range (the same
  ranges as S2), with the user's buy and sell points marked. Shown once
  stored prices exist; not for TL cash, nor for silver (no history source).
- **Transaction list**, newest first: date, buy/sell, quantity, unit price,
  total, fee, note.

**Bank deposit variant** (no transactions, no market price):
- Bank name, principal, annual interest rate, start date, term (days),
  maturity date, **days remaining** (or "matured").
- Accrued interest to date, current value, value at maturity.
- Progress toward maturity.

**Actions:**
- **Add transaction** (buy/sell) → S5 pre-filled with this instrument. TL cash
  has no Alış/Satış bar; more cash is added through S4.
- **Edit** or **delete** a transaction (delete asks for confirmation).
- **Edit deposit terms** (deposit only).
- **Delete holding** — confirmation required; explains that all its
  transactions will be removed.

**Rules:**
- Deleting/editing a transaction must not make the quantity held negative at
  any point in time; if it would, block with an explanation.
- A holding deleted on another device shows "Varlık bulunamadı", a way back
  and "Bu varlık artık portföyünüzde yok." instead of a blank page.

---

### S4 — Add holding

**Purpose:** create a new holding.

**Flow:**
1. **Pick asset type:** Gold & metals · Foreign currency · Investment fund · Stock · Crypto · Bank deposit · TL cash.
2. **Pick instrument** from the type's list (searchable for crypto; for funds
   search the TEFAS fund list by code or name; for stocks type a BIST ticker,
   validated by fetching its last close). Show the
   current price next to each option where available.
   - Instruments the user already holds are marked and, if chosen, lead to
     that holding's S5 instead of creating a duplicate.
3. **Continue:**
   - Market-priced types → straight into S5 to record the first purchase.
   - **Bank deposit** → deposit form:
     - Bank name (free text)
     - Principal (₺)
     - Annual gross interest rate (%)
     - Start date (≤ today)
     - Term in days (common presets: 32, 92, 181, 365, plus custom)
     - Optional note
     - Maturity date shown, calculated.
   - **TL cash** → amount + date.

---

### S5 — Add / edit transaction

**Purpose:** record a purchase or sale.

**Fields:**
| Field | Rules |
|---|---|
| Type | Buy / Sell |
| Instrument | Pre-selected (read-only when coming from S3/S4) |
| Date | Required; ≤ today; defaults to today |
| Quantity | Required; > 0; decimals allowed (e.g. 2.5 gram, 0.015 BTC); whole numbers for coin-type gold (çeyrek, yarım, tam, cumhuriyet) |
| Unit price (₺) | Required; > 0; **pre-filled with today's market price** when the date is today; user can override (e.g. jeweller's price) |
| Fee (₺) | Optional; ≥ 0 |
| Note | Optional, short text |

**Live-calculated summary (before saving):** total amount = quantity × price
(+ fee for buys / − fee for sells). For sells, also the realised gain/loss it
will produce.

**Validation:**
- Sell quantity ≤ quantity held on that date.
- No lower limit on the date, but warn if it is more than 10 years ago.
- All monetary input accepts Turkish formatting (comma as decimal separator).

**Actions:** Save · Cancel · Delete (when editing).

**Offline:** saving works offline; the transaction is marked as *pending sync*
until the device reconnects, then syncs automatically.

---

### S6 — Settings

**Sections & functions:**

1. **Display** (Görünüm)
   - Default unit (₺ / $ / gram altın).
   - Theme: Sistem / Açık / Koyu.
2. **Data**
   - Refresh prices now; show last update time.
   - Inflation data status: latest month available (e.g. "TÜFE: Eylül 2026").
   - Data sources (read-only list with attribution: Truncgil, CoinGecko,
     TEFAS, İş Yatırım, TCMB/TÜİK).
3. **Account** (only with an account; the sqflite and memory backends have none)
   - Display name, email.
   - Change password (email accounts only): sends a reset email.
   - Sign out (confirmation); S1 then says "Çıkış yapıldı."
   - Delete account and all data (strong confirmation: type SİL). Needs a
     connection and a sign-in from the last few minutes; otherwise nothing is
     deleted and the user is asked to sign in again. Afterwards S1 opens on
     "Hesap oluştur" and says the account was deleted.

4. **About**
   - App version, short description, "not financial advice" disclaimer.

Inflation data is read-only in the app: new months are added automatically
every month (see §7).

---

## 6. Key user flows

**F1 — First use**
Open app → S1 sign up → S2 empty state → add holding (S4) → pick "Çeyrek altın"
→ S5: buy 4 pieces on 12.03.2025 at 4.150 ₺ → S3 shows the holding → back to
S2 with total, gain and allocation populated.

**F2 — Daily check**
Open app → S2 shows last known values instantly → prices refresh in the
background → figures update with new timestamp.

**F3 — Switch unit**
On S2, switch ₺ → gram altın → total, gains, chart and list all re-expressed in
grams of gold → setting remembered next launch.

**F4 — Sell part of a holding**
S2 → USD holding → S3 → add transaction → Sell 500 USD → S5 shows realised
gain preview → save → quantity, realised gain and totals update.

**F5 — Offline entry**
No connection → offline indicator on S2 → add a buy in S5 → marked pending →
connection returns → syncs, pending mark disappears.

**F6 — Second device**
Sign in with the same account on another phone → identical portfolio →
change on one device appears on the other within seconds.

**F7 — A new inflation month arrives**
TÜİK publishes October's TÜFE in early November → the monthly update adds
"Ekim 2026" automatically → every user's real return now covers October and S6
shows "TÜFE: Ekim 2026". Nobody has to remember to do anything.

---

## 7. Data & sync behaviour

- **Account data** (holdings, transactions, preferences) is stored in the cloud
  (Firebase) under the user's account and is only ever visible to that user.
- **Sync** is automatic and near real-time across the user's devices.
- **First sign-in:** a portfolio kept on the device without an account
  (the sqflite backend) is copied into the account on the first sign-in and
  then removed from the device, once the server has all of it. The dashboard
  says "Bu cihazdaki N varlık hesabınıza aktarıldı." A holding of an
  instrument the account already has is merged into it.
- **Offline-first:** the app must open and be fully usable without a
  connection, using the last synced data and last known prices.
- **Prices:** fetched from public APIs at most every few minutes while the app
  is open; the latest snapshot is stored on the device and in a shared daily
  cloud cache, so values are available even if a price source is down.
- **Price history:** a daily price snapshot is kept for each instrument; this
  powers the value-over-time and price-history charts.
- **Inflation data:** monthly TÜFE index values, shared with all users and
  read-only in the app. A scheduled GitHub Action fetches the official TCMB
  series every month and updates the bundled file and the shared cloud copy.
  If an update is late, real returns are calculated up to the latest month
  available and labelled with it.

---

## 8. Calculation rules

All internal amounts are in ₺. Display conversion to $ or gram gold happens
last (§8.5).

### 8.1 Holding quantity and average cost (weighted average method)
- **Buy:** `newAvgCost = (qty × avgCost + buyQty × buyPrice + fee) / (qty + buyQty)`;
  `qty += buyQty`.
- **Sell:** `qty -= sellQty`; average cost unchanged.
  `realisedGain = sellQty × (sellPrice − avgCost) − fee`.
- Transactions are applied in date order (ties: creation order).

### 8.2 Nominal gain
- `currentValue = qty × currentPrice`
- `costBasis = qty × avgCost`
- `unrealisedGain = currentValue − costBasis`, `% = unrealisedGain / costBasis`
- **Portfolio:** `netInvested = Σ buys (incl. fees) − Σ sells (proceeds net of fees)`;
  `totalGain = totalValue − netInvested`; `% = totalGain / netInvested`
  (if `netInvested ≤ 0`, show amount only, % as "—").

### 8.3 Real gain (after TÜFE)
- Each cash flow is restated into today's money:
  `restated = amount × TÜFE(latest month) / TÜFE(month of the cash flow)`.
- `realNetInvested = Σ restated buys − Σ restated sells`
- `realGain = totalValue − realNetInvested`; `real % = realGain / realNetInvested`.
- If any cash flow falls in a month **after** the latest TÜFE month available,
  use the latest month for it. If any cash flow falls **before** the first
  month available, real figures are **unavailable**.

### 8.4 Bank deposit
- `days = min(today, maturity) − startDate`
- `accrued = principal × rate/100 × days / 365` (simple interest, gross)
- `currentValue = principal + accrued`
- `valueAtMaturity = principal × (1 + rate/100 × term/365)`
- For portfolio totals, a deposit counts as a buy of `principal` on its start
  date.

### 8.5 Unit conversion (display)
- **$:** `valueUSD = valueTRY / USDTRY` (rate at the same moment/day).
- **Gram altın:** `valueGold = valueTRY / GRAM_ALTIN price` (same moment/day).
- In charts, each day is converted with **that day's** rate, so the curve
  shows the real effect of the lira's movement.

### 8.6 Rounding & formatting
- ₺ and $: 2 decimals. Gram gold: 2 decimals + "gr". Crypto quantities: up to
  8 decimals. Fund units: up to 4 decimals; stocks: whole shares. Fund prices:
  up to 6 decimals (e.g. 5,139677 ₺). Percentages: 1 decimal with explicit sign (+5,2 % / −3,1 %).
  A gain percent that rounds to 0,0 takes the sign of its amount (a 5 ₺ loss
  reads −0,0 %, never +0,0 %). An allocation share above zero that rounds to
  0,0 reads <0,1 %.

---

## 9. Error & edge cases

| Case | Expected behaviour |
|---|---|
| A price source is down | Use last known price, flag affected holdings with its timestamp |
| All price sources down + no cache (fresh install, offline) | Holdings listed with cost basis only; values shown as unavailable |
| Sell more than held | Blocked with explanation |
| Deleting a buy that a later sell depends on | Blocked with explanation |
| Deposit matured | Labeled "matured"; value stops accruing; user can delete or keep it |
| Holding quantity reaches 0 | Holding stays (shows realised gain) until the user deletes it |
| Inflation data missing for the period | Real figures "unavailable" + reason |
| Session expired / signed out elsewhere | Return to S1; the app's state is rebuilt per account, so nothing of the previous user stays on screen (cached prices are not personal and stay) |
| Sync conflict (edited on two devices offline) | Last write wins; no user prompt needed |
| The server rejects a save that already showed as saved | The change is rolled back; toast "Değişiklik kaydedilemedi ve geri alındı." |
| Fund has not published today's price yet (TEFAS shows 0) | Use the previous business day's price; never value at 0 |
| Unknown fund code / stock ticker | "Bulunamadı" in the search; nothing is created |

---

## 10. Out of scope (this version)

- Shared / family portfolios.
- Income/expense or budget tracking.
- Tax calculations, withholding (stopaj) on deposits.
- Notifications and reminders.
- Multiple portfolios per user.
- Exporting / importing data (files). The only import is the one-time move
  of a device-only portfolio into the account, below.

## 11. Planned later (TODO, if time allows)

- **Family portfolio:** share a portfolio with family members via invite code,
  with owner / editor / viewer roles; live sync between their phones.

---

## 12. Glossary

| Term | Meaning |
|---|---|
| **Birikim** | Savings |
| **Gram altın** | Gold priced per gram |
| **Çeyrek / Yarım / Tam / Cumhuriyet altını** | Standard Turkish gold coins (quarter, half, full, Republic) |
| **22 ayar bilezik** | 22-carat gold bracelet, valued per gram |
| **Vadeli mevduat** | Time deposit at a bank |
| **TÜFE** | Turkish consumer price index (official inflation measure) |
| **Nominal gain** | Gain in raw currency terms |
| **Real gain** | Gain after removing the effect of inflation |
| **Net invested** | Total money put in minus money taken out |
