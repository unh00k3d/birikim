# User stories

Stories are grouped into epics that follow the screens (S1–S6). Each story has
acceptance criteria (AC), a priority, the technology it uses, and the
design screenshots to build from (`docs/design/screens/`).

**Priority:** **M** = must (MVP), **S** = should, **C** = could (stretch).
**Stage** (`08-roadmap.md`): EPIC 2–4 and most of 5–6 → stage 1 (sample data);
live-price parts → stage 2; funds & stocks (US-4.5, 4.6, 7.7) → stage 3, 13–23 Nov; persistence/offline → stage 4; EPIC 1 (auth),
US-5.5 sync, US-6.5, US-6.6, US-7.1 → stage 5; charts US-2.6/3.2 → stage 6.
**Status:** `Done` = implemented and covered by tests · `—` = not started.

The single persona is **Elif**: she keeps savings in gold coins, dollars, a bank
deposit and a little crypto, and wants one total and to know whether it beat
inflation. She is not a finance professional.

---

## EPIC 1 — Authentication (S1)

| ID | Story | Pri | Topic | Status |
|---|---|---|---|---|
| US-1.1 | As Elif, I can **create an account** with name, email and password so my data is saved to my account. | M | Forms, Firebase Auth | Done |
| US-1.2 | As Elif, I can **sign in** with email and password. | M | Firebase Auth | Done |
| US-1.3 | As Elif, I can **continue with Google** instead of a password. | S | Firebase Auth | Done |
| US-1.4 | As Elif, I can **reset a forgotten password** by email. | S | Firebase Auth | Done |
| US-1.5 | As Elif, I see a **clear Turkish message** when sign-in fails. | M | Error handling | Done |
| US-1.6 | As a returning user, I **open straight into the dashboard** without signing in again. | M | Navigation, state | Done (AuthGate) |

**AC**
- 1.1 Segmented control *Giriş yap / Hesap oluştur*. Sign-up fields in order: Ad soyad, E-posta, Şifre, Şifre tekrar. Validation on submit: email format, password ≥ 6, passwords match. A `users/{uid}` document is created.
- 1.2 Success replaces S1 with S2 (no back to S1).
- 1.3 Google button "Google ile devam et"; first Google sign-in creates `users/{uid}`.
- 1.4 "Şifremi unuttum" switches to forgot mode (CTA "Sıfırlama e-postası gönder", link "Girişe dön"); success shows the info box.
- 1.5 Errors use the error box with the handoff copy: invalid email, short password, mismatch, no account, wrong password, email in use, no internet, too many attempts.
- 1.6 While Firebase restores the session, show a blank/splash screen, never a flash of S1.

**Design:** `01-S1-signin.png`, `02-S1-signup.png`, `03-S1-signin-error.png`, `20-dark-signup.png`

---

## EPIC 2 — Dashboard (S2)

| ID | Story | Pri | Topic | Status |
|---|---|---|---|---|
| US-2.1 | As Elif, I see my **total savings** valued at today's prices. | M | API/JSON, MVVM | Done |
| US-2.2 | As Elif, I can **switch the unit** between ₺, $ and gram gold, and every figure changes. | M | State (Provider), animation | Done |
| US-2.3 | As Elif, I see my **nominal and real (after TÜFE) gain** side by side with one sentence explaining the gap. | M | Domain logic | Done |
| US-2.4 | As Elif, I see **how fresh the prices are** (live / refreshing / offline / stale / one failed). | M | Async, error handling | Done |
| US-2.5 | As Elif, I can **refresh prices** with ↻ or pull-to-refresh, and old values stay visible meanwhile. | M | Async | Done |
| US-2.6 | As Elif, I see a **value-over-time chart** with net invested, ranges 1A/3A/6A/1Y/Tümü and a Nominal/Reel toggle. | M | fl_chart | Done |
| US-2.7 | As Elif, I see the **allocation** by asset type. | M | Charts | Done |
| US-2.8 | As Elif, I see **all holdings grouped by type** with value and gain %, and can open one. | M | Navigation, lists | Done |
| US-2.9 | As a new user with no holdings, I see an **empty state** that invites me to add the first one. | M | UX | Done |
| US-2.10 | As Elif, the dashboard **works offline** from cached data. | M | sqflite, Firestore offline | Done |

**AC**
- 2.1 Hero "Toplam birikim" with integer part large and decimals + unit small; counts up when the value changes (700 ms, from previous value).
- 2.2 3-segment control; thumb slides 280 ms; total counts up from 0.82× (450 ms); selection persists across launches (SharedPreferences); haptic `selectionClick`.
- 2.3 Gain card: left *Nominal getiri* (% + amount), right *Reel getiri · TÜFE sonrası* on a tinted cell; comparison bar; insight sentence (two variants in the handoff). If real is unavailable: "Hesaplanamıyor" + reason, footer hidden — **never** a nominal number in its place.
- 2.4 Status chip variants and copy exactly as in the handoff (live, refreshing, offline, stale > 24 h, 1 failed). S3 shows the red failed-price box with the last price time (`35-state-price-failed-detail.png`).
- 2.5 ↻ spins and values pulse to 40 % while refreshing; toast "Fiyatlar güncellendi."; `RefreshIndicator` in gold, haptic at threshold.
- 2.6 Value line (gold, area) + dashed net-invested line; each day converted at **that day's** USD/gram rate; Reel restates both lines; caption when TÜFE coverage is missing. Range + mode persist. Needs US-7.2 (price history).
- 2.7 Stacked bar + rows (colour, name, amount, %). Asset-type colours from tokens.
- 2.8 Group order gold → fx → fund → stock → crypto → deposit → cash; group header with total; row sub-lines per handoff (deposit: "%42,0 · 25 gün kaldı" / "Vadesi doldu"; qty 0: "Kalmadı · gerçekleşen +X"; failed price line).
- 2.9 Headline, paragraph, 3 numbered steps, CTA "İlk varlığınızı ekleyin"; no zero-filled charts; FAB hidden.
- 2.10 With no network the app opens with the last prices and portfolio; chip shows offline + timestamp; "Bağlantı geldi — bekleyen işlemler senkronize edildi." toast on reconnect.

**Design:** `04-S2-dashboard.png`, `21-dark-dashboard.png`, `30-state-empty.png`, `31-state-offline.png`, `33-state-stale-prices.png`, `34-state-price-failed-dashboard.png`, `36-state-real-unavailable.png`, `42-F1-step7-first-dashboard.png`

---

## EPIC 3 — Holding detail (S3)

| ID | Story | Pri | Topic | Status |
|---|---|---|---|---|
| US-3.1 | As Elif, I see a holding's **quantity, value, average cost, invested, unrealised, realised and real gain**. | M | Domain logic | Done |
| US-3.2 | As Elif, I see the instrument's **price history** with my buys and sells marked. | S | fl_chart | Done |
| US-3.3 | As Elif, I see the holding's **transactions**, newest first, with pending-sync marks. | M | Lists, Firestore | Done |
| US-3.4 | As Elif, I can **tap a transaction to edit or delete it**. | M | Navigation | Done |
| US-3.5 | As Elif, I see a **deposit's terms, accrued interest, progress and days left**. | M | Domain logic | Done |
| US-3.6 | As Elif, I can **edit a deposit's terms**. | S | Forms | Done |
| US-3.7 | As Elif, I can **delete a holding** with all its transactions after confirming. | M | Firestore batch | Done |

**AC**
- 3.1 Header (name, "{qty unit} elde", value in selected unit, unrealised line); stats grid as in the handoff; real gain cell tinted with note "TÜFE {Ay Yıl} ile" or "Hesaplanamıyor" + reason. Failed price → red box with last-price timestamp.
- 3.2 Range buttons like S2; green/red markers at transaction date and price.
- 3.3 Rows: Alış/Satış chip, "{qty} × {price}", meta "date · Komisyon x · note", total; pending → "Senkronizasyon bekliyor".
- 3.4 Opens S5 in edit mode. Sticky bar "Alış ekle" / "Satış ekle" (hidden for cash and deposits).
- 3.5 Header "{Bank} vadeli mevduat"; progress card; stats incl. "Brüt faiz, stopaj hariç".
- 3.7 Confirm sheet copy: "“Çeyrek altın” ve ona ait 2 işlemin tamamı silinir. Bu işlem geri alınamaz."; returns to S2.

**Design:** `05-S3-detail-ceyrek.png`, `06-S3-detail-usd.png`, `07-S3-detail-deposit.png`, `16-confirm-delete-holding.png`, `22-dark-detail.png`, `35-state-price-failed-detail.png`, `41-F1-step6-first-detail.png`

---

## EPIC 4 — Add holding (S4)

| ID | Story | Pri | Topic | Status |
|---|---|---|---|---|
| US-4.1 | As Elif, I **choose what to add** from five asset types. | M | Navigation | Done |
| US-4.2 | As Elif, I **pick an instrument** and see its live price; ones I already hold are marked and open the existing holding. | M | API/JSON | Done |
| US-4.3 | As Elif, I **add a bank deposit** with bank, principal, rate, start date and term, and see maturity and final value live. | M | Forms + validation | Done |
| US-4.4 | As Elif, I **add TL cash** directly. | M | Forms | Done |
| US-4.5 | As Elif, I **add an investment fund** by searching its TEFAS code or name. | M | API/JSON, search | Done |
| US-4.6 | As Elif, I **add a stock** by its Borsa İstanbul ticker. | M | API/JSON | Done |

**AC**
- 4.1 Step caption "1 / 2"; 5 cards (colour bar, name, description, ›). Deposit → deposit form; cash → S5 cash mode.
- 4.2 Crypto has search "Ara: BTC, Ethereum…"; "Sonuç yok" for no match; "Portföyde" chip; choosing a held instrument → S5 on the **existing** holding (no duplicates).
- 4.3 Term presets 32 / 92 / 181 / 365 / Özel; summary card (Vade sonu, shown once the term is set, Vade sonu değeri, Brüt faiz getirisi); validation messages; "Mevduatı kaydet".
- 4.4 Same S5 form with title "Nakit ekle", price fixed at 1.

- 4.5 S4 type list gains *Yatırım fonu*; step 2 searches the TEFAS fund list (code + name, cached daily), shows the latest price and its date; "Bulunamadı" when nothing matches. Unit *pay*.
- 4.6 S4 type list gains *Hisse senedi*; step 2 takes a ticker (e.g. ASELS), fetches its last close to validate it, shows price and date. Unit *adet*, whole shares only.

**Design:** `08-S4-add-type.png`, `09-S4-add-gold.png`, `10-S4-add-crypto.png`, `11-S4-deposit-form.png`. Funds and stocks have no frames — reuse the crypto search pattern (`10-S4-add-crypto.png`); two new asset-type colours are needed (suggestion: fund `#6E8B3D`, stock `#3E6E9E`).

---

## EPIC 5 — Add / edit transaction (S5)

| ID | Story | Pri | Topic | Status |
|---|---|---|---|---|
| US-5.1 | As Elif, I **record a purchase** with date, quantity, unit price, fee and note. | M | Forms + validation | Done |
| US-5.2 | As Elif, the **unit price is pre-filled** with the market price for the chosen date, until I change it. | S | API, price history | Done |
| US-5.3 | As Elif, I **record a sale** and see the realised gain before saving. | M | Domain logic | Done |
| US-5.4 | As Elif, I am **stopped from invalid input** with a clear message (incl. overselling). | M | Validation, error handling | Done |
| US-5.5 | As Elif, I can **save while offline**; it's marked pending and syncs automatically. | M | Firestore offline | Done |
| US-5.6 | As Elif, I can **edit or delete** a transaction, unless that breaks a later sell. | M | Validation | Done |

**AC**
- 5.1 Alış/Satış control (sell active = negative colour); read-only instrument row; date picker max today, warning if > 10 years ago; quantity + price side by side; fee + note (max 60 chars); live summary (Tutar, Komisyon eklenir/düşülür, Toplam); "Kaydet".
- 5.2 Hint "Bugünün piyasa fiyatı: X. Kuyumcu fiyatınız farklıysa değiştirin." for gold, "… Fiyatınız farklıysa değiştirin." for FX and crypto; "Son bilinen fiyat (date time): X." when the price is a cached one (offline or failed). A price left as prefilled is saved unrounded. Past dates need US-7.2.
- 5.3 Summary adds "O tarihte elde" and "Gerçekleşecek kâr/zarar" in gain colour.
- 5.4 Messages (handoff): quantity > 0; whole coins integer; price > 0; "Bu tarihte en fazla X satabilirsiniz."; negative later quantity; error box shakes ±4 px, haptic heavy; the field it is about gets a `negative` border and scrolls into view until edited (deposit form too). Turkish number input (`5.650,00`).
- 5.5 Offline note under the form; row shows "Senkronizasyon bekliyor" until synced.
- 5.6 "İşlemi sil" with confirm sheet; blocked delete message from handoff. Success → back to S3, new row flashes gold, toast ✓.

**Design:** `12-S5-buy.png`, `13-S5-sell.png`, `24-dark-sell.png`, `32-state-offline-pending-tx.png`, `37-state-oversell-error.png`, `40-F1-step5-first-buy.png`

---

## EPIC 6 — Settings (S6)

| ID | Story | Pri | Topic | Status |
|---|---|---|---|---|
| US-6.1 | As Elif, I set my **default unit**. | M | Local storage | Done |
| US-6.2 | As Elif, I can use a **dark theme**. | S | Theming | Done |
| US-6.3 | As Elif, I can **refresh prices**, see the **TÜFE coverage** and the **data sources**. | S | — | Done |
| US-6.4 | As Elif, I can **change my password** (reset email). | C | Firebase Auth | Done |
| US-6.5 | As Elif, I can **sign out**, or **delete my account and all data** after typing SİL. | M | Firebase Auth/Firestore | Done |
| US-6.6 | As Elif, **new TÜFE months arrive automatically** every month, so my real return stays current without anyone doing anything. | M | CI (GitHub Actions), Firestore | Done (`tufe.yml`) |

**AC**
- 6.2 Handoff has a toggle; built as a "Tema" segmented control Sistem / Açık / Koyu, default Sistem, saved at once.
- 6.3 Rows "Fiyatları şimdi yenile", "Enflasyon verisi — TÜFE: Eylül 2026 · 33 aylık endeks · ilk ay Ocak 2024", "Veri kaynakları".
- 6.5 Sign-out confirm sheet; delete-account sheet requires typing **SİL** (Turkish dotted İ, compare with `toUpperCase` in tr locale); deletes Firestore data then the auth user; clears sqflite. Handle `requires-recent-login`.
- 6.6 `.github/workflows/tufe.yml` runs on the 5th and 10th of each month (and on demand); fetches EVDS series `TP.GENENDEKS.T1` with the `EVDS_API_KEY` secret; commits the updated `assets/data/tufe.json`; from stage 5 also writes `inflation/tufe` with a service-account secret. A failed run fails the workflow (GitHub emails the owner); the app keeps the last good data. S6 shows the latest month.

**Design:** `14-S6-settings.png`, `17-confirm-delete-account.png`, `25-dark-settings.png` (the design's admin section and `15-S6-admin-tufe.png` are out of scope)

---

## EPIC 7 — Platform & quality

| ID | Story | Pri | Topic | Status |
|---|---|---|---|---|
| US-7.1 | As the developer, **security rules** ensure a user can only access their own data and nobody can change the shared TÜFE data from the app. | M | Firebase rules | Done (`firestore.rules`, deployed) |
| US-7.2 | As the app, I keep **daily price history** in sqflite for charts and past-date price prefill. | M | sqflite, API | Done |
| US-7.3 | As Elif, interactions have the designed **motion and haptics**, and respect reduce-motion. | S | Animations | Done |
| US-7.4 | As the developer, the **calculations are unit-tested** against the prototype numbers. | M | Testing | Done (`test/`) |
| US-7.5 | As the developer, the repo has **README with setup, screenshots, APK and 2-min video**. | M | Delivery | README done; APK and video with the release |
| US-7.6 | As Elif, the app has a **real icon and wordmark**. | C | — | Done |
| US-7.7 | As the app, I get **fund prices from TEFAS** and **stock closes from İş Yatırım**, with daily history, and treat weekends/holidays as normal. | M | API/JSON, sqflite | Done |

---

## Stretch / later

| ID | Story | Pri |
|---|---|---|
| US-8.1 | **Home-screen widgets** (4×2 summary, 2×2 total, 2×2 gold, 4×1 strip) with config screen — `50-home-widgets.png`, `home_widget` package. | C |
| US-8.2 | **Family portfolio**: share a portfolio via invite code with owner / editor / viewer roles. | C |
