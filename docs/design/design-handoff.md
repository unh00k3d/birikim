# Handoff: Birikim — personal savings & inflation tracker (Android, Flutter)

## Overview
Birikim brings together savings held as gold, foreign currency, crypto, bank deposits and TL cash into one portfolio valued at live prices. It answers one question: **did my savings beat Turkish inflation (TÜFE)?**

This package holds the hi-fi design for every screen in the functional spec (S1–S6), all edge and error states, a dark theme, home-screen widgets, and a motion and haptics spec.

The functional spec ("Birikim — Functional Specification") remains the source of truth for **behaviour and calculations**. This README is the source of truth for **look, layout and interaction feel**. Where the two disagree, this README notes it explicitly (see *Deviations*).

## About the design files
The files in `prototype/` are **design references built in HTML**. They are working prototypes that show the intended look and behaviour; they are **not production code**. Rebuild them in **Flutter** (the spec's target) using idiomatic widgets: `Scaffold`, `CustomScrollView`, `showModalBottomSheet`, `CustomPainter` for charts, and so on.

To view them, open any `.dc.html` file in Chrome. `support.js` must sit next to them.
- `Birikim.dc.html` is the single interactive prototype. Every screen is clickable, and the forms validate and calculate live.
- `Birikim Overview.dc.html` is a pan/zoom board with every screen and state side by side. It is the best place to start.
- `Birikim Widgets.dc.html` holds the home-screen widgets and the widget configuration screen.

The prototype's logic (the `class Component` script at the bottom of `Birikim.dc.html`) is a readable reference for the §8 calculations. It covers the weighted average cost, realised gain, TÜFE restatement and simple-interest deposits. Port the formulas from the spec, and use the prototype to cross-check numbers.

## Screenshots — start here
`screens/` contains a full-height PNG of **every screen and state** (35 images, indexed in `screens/README.md`). Look at the matching PNG before building each screen; the spec text below gives the exact values.

## Fidelity
**High-fidelity.** Colours, type, spacing, radii, copy and motion are final. Recreate them pixel-for-pixel at a 392dp logical width; the mock is 392px wide inside a 412px bezel. All values are in `tokens.json`, and `flutter/birikim_theme.dart` gives a starting `ThemeExtension`.

## Design language (summary)
- **Light theme:** warm paper ground (`#F6F3EC`), off-white cards (`#FFFDF8`), near-black ink (`#1D1B17`) and a single gold accent (`#B0832F`).
- **Dark theme:** mirrors the same roles (see tokens).
- **Two typefaces:**
  - **Newsreader** (serif) for numbers that matter: the hero total, screen titles and the wordmark.
  - **Hanken Grotesk** for all UI text.
  - All money, percentage and quantity text uses **tabular figures**.
- **Gain colours:** positive `#2F6E4A` and negative `#A8432E` carry meaning only. Never use them decoratively.
- **Surfaces:** cards are flat with a 1px border (`#E2DCCF`, radius 18). The only shadows are on the FAB, the toast, the segmented-control thumb and widgets.
- **Icons:** none beyond text glyphs (← › ↻ + ✓). This keeps the UI typographic. Use Material Symbols at weight 300 if you prefer real icons, but keep the count minimal.
- **Locale:** `tr-TR` throughout.
  - Formats: `633.669,38 ₺`, `13.525,49 $`, `98,86 gr`.
  - Percentages: `+30,7 %` / `−0,9 %`. Use the true minus `U+2212` and a space before %.
  - Dates: `21.10.2026`.
  - Use `intl` `NumberFormat('#,##0.00', 'tr_TR')`.

---

## Screens

The global layout is a 20dp horizontal screen padding. Vertical stacks use an 18dp gap on S2 and S3 and a 14–16dp gap in forms. Status bar height is 34.

Sub-screens have a top bar 56 high: a 44×44 back button "←" (22sp), then the title (Hanken 15/600), with an optional right-hand caption.

### S1 — Welcome / Sign in / Sign up
- **Layout:** a scrolling column with 28dp horizontal padding and 28dp gaps.
- **Brand block:**
  - Gold circle 44 with "B" (Newsreader 24, colour `surface`).
  - "Birikim" in Newsreader 44.
  - Pitch line in Hanken 16/1.45, `inkMuted`: *"Altın, döviz, kripto ve mevduatınız tek bir toplamda. Ve asıl soru: birikiminiz enflasyonu yendi mi?"*
- **Segmented control "Giriş yap | Hesap oluştur":**
  - Track `track`, radius 12, padding 4.
  - Thumb `surface` with radius 9, height 40 and a thumb shadow.
- **Fields:** label (13/500, `inkMuted`) above the input. Inputs are 52 high, radius 12, with a 1px `borderInput` border and `surface` fill. The focus border is `gold`.
  - Sign-up order: Ad soyad, E-posta, Şifre, Şifre tekrar.
  - Sign-in: E-posta, Şifre.
- **Primary button:** 54 high, radius 14, `ink` fill, `onInk` text 16/600.
- **Google button:** same size, outlined, with a G mark and the label "Google ile devam et".
- **Text link:** "Şifremi unuttum" (`link`, 14/600). In forgot mode the link reads "Girişe dön" and the CTA reads "Sıfırlama e-postası gönder".
- **Message boxes:** radius 12, padding 12/14.
  - Errors use `negativeBg` / `negativeInk`.
  - Info (e.g. reset sent) uses `positiveBg` / `positiveInk`.
- **Error copy:**
  - "Geçerli bir e-posta adresi girin."
  - "Şifre en az 6 karakter olmalı."
  - "Şifreler eşleşmiyor."
  - "Bu e-posta ile kayıtlı bir hesap yok."
  - "Şifre hatalı. Tekrar deneyin veya şifrenizi sıfırlayın."
  - Also needed but not mocked: email already in use, no internet, too many attempts. Use the same box style.

### S2 — Dashboard (root)
From top to bottom:
1. **Header row:**
   - "Birikim" wordmark in Newsreader 28.
   - Right side: refresh button, a 40 circle with an outlined `borderInput` border and the "↻" glyph, which spins while refreshing.
   - "Ayarlar" pill, 40 high, radius 20, outlined.
2. **Status chip:** full width, padding 8/12, radius 10, a 7dp dot and 13/500 text.
   - live: `positiveBg` / `positiveInk` / dot `positive`, text "Fiyatlar: 14:02 · canlı"
   - refreshing: `goldTint` / `#5E4415` / dot `gold`, text "Fiyatlar güncelleniyor… son değerler gösteriliyor"
   - offline: `track` / `inkSecondary` / dot `inkFaint`, text "Çevrimdışı · kayıtlı veriler · Fiyatlar: 20.10.2026 18:40"
   - stale (>24h): `negativeBg` / `negativeInk` / dot `negative`, text "Fiyatlar eski · 19.10.2026 09:12 itibarıyla"
   - one price failed: as stale, text "Fiyatlar: 14:02 · 1 varlığın fiyatı alınamadı"
3. **Unit switcher:** a 3-segment control "₺ Lira | $ Dolar | Gram altın".
   - Track `track`, radius 12, padding 3, height 36.
   - The **thumb slides**: 280ms, `cubic-bezier(.2,.8,.2,1)`.
   - The selection persists (SharedPreferences) and re-expresses every money figure on S2 and S3.
4. **Hero:**
   - "Toplam birikim" (13/500, `inkMuted`).
   - Integer part in Newsreader 50, letter-spacing −0.025em, then ",38" and the unit symbol in Newsreader 26, `inkFaint`.
   - The number **counts up** when it changes (see Motion).
5. **Gain card:** a 2-column grid with a border and radius 18.
   - Left, "Nominal getiri": % in 22/600 gain colour, amount in 13/500 `inkMuted`.
   - Right, "Reel getiri · TÜFE sonrası": on a `surfaceHighlight` tint, same structure.
   - The right cell is tinted on purpose: *real* is the product's point.
   - Full-width footer: an 8dp comparison bar (track `track`; nominal fill `goldSoft`; real fill `gold`; widths are each % relative to the larger of the two) and one insight sentence (13/500, `inkSecondary`):
     - if realGain ≥ 0: *"Enflasyon, nominal kazancınızın {nominal−real} kadarını eritti. TÜFE: {Ay Yıl}."*
     - if realGain < 0: *"Nominal olarak kârdasınız, ama enflasyondan sonra alım gücünüz {|real|} azaldı."*
   - **Real unavailable:** the right cell shows "Hesaplanamıyor" (16/600, `inkFaint`) plus the reason (12/1.35). The footer is hidden. Never show a nominal number in its place.
6. **Value chart card** (padding 16):
   - Title "Zaman içinde değer".
   - Mini toggle "Nominal | Reel": 26 high, active = `ink` fill with `onInk` text.
   - Legend: Değer = 2px gold line; Net yatırılan = 2px dashed `inkFaint`.
   - Chart is 150 high:
     - Value line in gold, 2.2px, round joins, with a 10% gold area under it.
     - Net invested as a dashed 1.5px line, dash 4/4.
     - A 4dp gold end dot with a 2px `surface` ring.
     - Two faint gridlines at top and bottom; max/min labels top-right and bottom-right (11/500 `inkFaint`); start date bottom-left and "Bugün" bottom-right.
   - Range buttons "1A 3A 6A 1Y Tümü": 32 high; active = `track` fill.
   - Each day is converted at **that day's** USD or gram rate (spec §8.5).
   - In Reel mode both lines are restated into today's money.
   - If TÜFE coverage is missing, show the caption "Reel grafik için enflasyon verisi eksik; nominal gösteriliyor."
7. **Dağılım (allocation):**
   - A 14dp stacked bar, radius 7, with 2dp gaps between segments.
   - Then rows (padding 9, divider): a colour square, the type name, the amount in `inkMuted` and the % right-aligned (600).
   - Asset-type colours are in tokens.
8. **Varlıklar (holdings):** grouped by type in the order gold → fx → crypto → deposit → cash.
   - Group header: overline name left, group total right.
   - Each group is one card; rows are padded 14/16 with dividers.
   - Row left: name (15/600) and sub-line (13/500): "6 adet · ort. 6.793,33 ₺". For a deposit: "%42,0 · 25 gün kaldı" or "Vadesi doldu".
   - Row right: value (15/600) and gain % (13/600, gain colour).
   - Failed price: an extra red line "Fiyat alınamadı · son fiyat 20.10.2026 18:40".
   - Holding at qty 0: sub-line "Kalmadı · gerçekleşen +X".
9. **Footer caption:** "Aşağı çekin veya ↻ ile fiyatları yenileyin · Yatırım tavsiyesi değildir".
10. **FAB "+ Varlık ekle":** 56 high, radius 28, `ink` fill, "+" in `goldSoft`, fab shadow.
    - Pinned 20 from the right and 24 from the bottom.
    - The scroll content has 150 bottom padding so the last row clears it.

**Empty state** (replaces items 4–9 and hides the FAB):
- Headline in Newsreader 34: "Tüm birikiminiz, tek bir toplamda."
- A body paragraph.
- 3 numbered steps: Newsreader numerals in gold, with dividers.
- A primary button: "İlk varlığınızı ekleyin".
- No zero-filled charts.

### S3 — Holding detail
- **Top bar:** "←", the type name, and the selected unit on the right.
- **Header:**
  - Instrument name in Newsreader 30.
  - "{qty unit} elde" (14/500).
  - Value in the selected unit, Newsreader 40.
  - Unrealised line: "Gerçekleşmemiş +X (+Y %)" in the gain colour, 14/600.
  - Failed price: a red box "Güncel fiyat alınamadı. 20.10.2026 18:40 tarihli son fiyat kullanılıyor."
- **Stats grid:** 2 columns in one bordered card. Each cell has key 12/500, value 15/600 and an optional 11px note.
  - Birim fiyat (note: "Bugün 14:02")
  - Ortalama maliyet
  - Toplam yatırılan ("Eldeki miktarın maliyeti")
  - Gerçekleşmemiş (note: %)
  - Gerçekleşen ("Geçmiş satışlardan" / "Satış yok")
  - **Reel getiri**: tinted cell, note "TÜFE {Ay Yıl} ile", or "Hesaplanamıyor" with the reason
- **Price history card:**
  - Price line in `ink` 1.8px with a 6% ink area, 130 high.
  - Buy and sell markers: 5dp circles, green for buy and red for sell, with a 2px `surface` ring, placed at the transaction date and price.
  - Same range buttons as S2.
- **İşlemler (transactions):** newest first, inside a card.
  - Each row: a side chip "Alış"/"Satış" (`positiveBg`/`negativeBg`), "{qty} × {price}", meta "date · Komisyon x · note", and the total right-aligned.
  - Pending rows add "Senkronizasyon bekliyor" (12/600, `link`).
  - Tapping a row opens S5 in edit mode.
- **Sticky bottom bar:** paper with a gradient fade.
  - "Alış ekle" (filled) and "Satış ekle" (outlined), each 54 high.
  - Hidden for TL cash and deposits.
- **"Varlığı sil":** a text button in `negative`. It opens the confirm sheet: *"“Çeyrek altın” ve ona ait 2 işlemin tamamı silinir. Bu işlem geri alınamaz."*

**Deposit variant:**
- Header: "{Bank} vadeli mevduat", with the line "Anapara X · %42,0 brüt".
- "Vadeye ilerleme" card: a 10dp progress bar (gold fill), "N gün kaldı" or "Vadesi doldu" (in `negative`), and the start and maturity dates beneath.
- Stats: Anapara, Yıllık faiz, Başlangıç, Vade, Vade sonu, Birikmiş faiz, Güncel değer, Vade sonu değeri, Reel getiri (note "Brüt faiz, stopaj hariç").
- Button: "Mevduat koşullarını düzenle".

### S4 — Add holding (2 steps)
- The top bar shows a step caption "1 / 2" or "2 / 2".
- **Step 1, "Ne eklemek istersiniz?":** 5 cards (padding 16, radius 16).
  - Each card: a 12×40 colour bar, the type name (16/600), a description (13), and "›".
  - Deposit goes to the deposit form; TL cash goes straight to S5 in cash mode.
- **Step 2, instrument list:**
  - Title is the type name.
  - Crypto adds a search field ("Ara: BTC, Ethereum…").
  - Rows show name, sub-line (holding qty if held, otherwise the unit), an optional "Portföyde" chip (`goldTint`/`goldTintInk`) and the live price.
  - Choosing a held instrument opens S5 on the **existing** holding.
  - Empty search: "Sonuç yok".
- **Deposit form:**
  - Fields: Banka; Anapara (₺) and Yıllık brüt faiz (%) side by side (1.4fr / 1fr); Başlangıç tarihi; Not.
  - Vade: preset chips 32 / 92 / 181 / 365 / Özel (44 high, active = `ink` fill). Özel reveals a number field.
  - Live summary card (`surfaceHighlight`): Vade sonu, Vade sonu değeri, Brüt faiz getirisi (+, `positive`).
  - Sticky save button: "Mevduatı kaydet".

### S5 — Add / edit transaction
- **Top bar:** "Vazgeç", then the centred title ("Alış ekle", "Satış ekle", "İşlemi düzenle" or "Nakit ekle").
- **Alış | Satış segmented control:** 42 high. The active segment is `ink` for buy and `negative` for sell.
- **Instrument row:** read-only, on a `track` fill.
- **Tarih:** a date picker, max today. If the date is more than 10 years ago, show a warning line in `link`: "Bu tarih 10 yıldan eski. Doğru olduğundan emin misiniz?"
- **Miktar ({unit}) and Birim fiyat (₺):** side by side, 1fr / 1.25fr, input text 18/600.
  - The price is **pre-filled** with the market price for the chosen date, until the user edits it.
  - Hint under the price: "Bugünün piyasa fiyatı: X. Kuyumcu fiyatınız farklıysa değiştirin."
- **Komisyon (₺) and Not:** side by side, 1fr / 1.6fr; note max 60 characters.
- **Live summary card:**
  - Tutar, and Komisyon (eklenir/düşülür).
  - For a sell, also "O tarihte elde" and "Gerçekleşecek kâr/zarar" in the gain colour.
  - Then a divider and "Toplam" with the amount in Newsreader 26.
- **Error box:** shown on save, with a shake. Copy:
  - "Miktar sıfırdan büyük olmalı."
  - "Çeyrek altın için miktar tam sayı olmalı."
  - "Birim fiyat sıfırdan büyük olmalı."
  - "Bu tarihte en fazla 4.500 USD satabilirsiniz."
  - "Bu değişiklik sonraki bir satışta eldeki miktarı negatife düşürür."
  - "Bu alış silinemez: sonraki bir satış bu miktara dayanıyor. Önce satışı düzenleyin."
- **Offline note:** "Çevrimdışısınız. İşlem kaydedilir ve bağlantı gelince otomatik senkronize edilir."
- **Edit mode:** adds "İşlemi sil" (text, `negative`), which opens the confirm sheet.
- **Sticky "Kaydet":** 54 high. Success returns to S3, flashes the new row and shows a toast with ✓.
- **Number input:** accept Turkish formatting (`5.650,00`). A comma is the decimal separator; dots are thousands separators when a comma is present or the pattern is `d.ddd`.

### S6 — Settings
Overline sections, each a bordered card of rows (padding 14/16, title 15/600, optional 12px sub-line, value on the right):
- **Görünüm:** default unit rows with a ✓ on the active one, plus "Koyu tema".
- **Veri:**
  - Fiyatları şimdi yenile (shows the time).
  - Enflasyon verisi "TÜFE: Eylül 2026", with the sub-line "33 aylık endeks · ilk ay Ocak 2024".
  - Veri kaynakları: Truncgil · CoinGecko · TCMB / TÜİK.
- **Hesap:**
  - Name and email.
  - Şifre değiştir, which sends a reset email and shows a toast.
  - Çıkış yap, with a confirm sheet.
  - "Hesabı ve tüm verileri sil" in `negative`. Its confirm sheet requires typing **SİL** (Turkish dotted İ).
- **Yönetici (admin only):** "Enflasyon verisi (TÜFE)" opens the admin sub-page.
  - An "Ay ekle / düzenle" card: month picker plus index field, then "Kaydet".
  - The list shows the last 14 months: "Eylül 2026 · aylık +1,4 % · 4.412,07". Tapping a row loads it into the form.
  - Toast after saving: "Ekim 2026 eklendi — tüm kullanıcıların reel getirisi yeniden hesaplandı."
- **About footer:** "Birikim 1.0.0 · … yatırım tavsiyesi değildir."

### Shared surfaces
- **Confirm bottom sheet:**
  - Scrim, `sheet` radius 24 at the top, padding 22, a 40×4 handle.
  - Title in Newsreader 26, body 15/1.45.
  - Optional type-to-confirm field.
  - Buttons: "Vazgeç" (outlined) and the action (`ink`, or `negative` when destructive), each 52 high.
- **Toast:**
  - Sits 96 from the bottom with 20 side margins.
  - `ink` fill, `onInk` text 14/500, radius 14, toast shadow.
  - Success toasts lead with a 24dp gold ✓ circle that pops in.
  - Dwell is 2.6s.

### Home-screen widgets (`Birikim Widgets.dc.html`)
Built with Jetpack Glance or `home_widget`. Corner radius 28, `surface` fill, widget shadow, padding 16–20.
- **4×2 summary:**
  - Mark + "Birikim" + "Fiyatlar 14:02 ↻".
  - Total in Newsreader 38, with decimals at 20.
  - "Nominal +30,7 %   Reel −0,9 %".
  - A 40dp sparkline of value vs. net invested (dashed).
- **2×2 total:** "Toplam", value in Newsreader 30, a reel % chip and the time.
- **2×2 gold:** `goldSoft`-family fill (light `#E9D6A8` / ink `#3B2B0E`). Shows "Altın cinsinden" and "98,86 gr", with "= 633.669 ₺ · gram 6.410 ₺" underneath.
- **4×1 strip:** pill radius 36. Mark, total in the chosen unit, reel %, and a 52dp "+" that deep-links to S4.
- **States:**
  - offline/stale: the timestamp becomes a chip
  - real unavailable: show the nominal chip and the reason
  - amounts hidden: "••••••", percentages only
  - empty: "İlk varlığınızı eklemek için dokunun."
  - signed out: "Birikiminizi görmek için giriş yapın."
- **Config activity:** a live preview, a unit segmented control, "Getiri: Reel (TÜFE) | Nominal", a "Tutarları gizle" switch (46×28; track `gold` when on), and "Widget’ı ekle".
- **Taps:** tapping the widget body opens S2; tapping ↻ triggers a background refresh.

---

## Interactions & behaviour
- **Navigation:** S2 is the root. S3, S4, S5 and S6 push on top of it. Saving a transaction returns to S3 of that holding, and deleting a holding returns to S2.
- **Pull to refresh:** spec'd but not mocked. Use `RefreshIndicator` restyled in gold, with a 72dp threshold and a haptic tick at the threshold.
- **Refresh:** keep the last known values visible. Spin ↻, pulse the values to 40% opacity, then count up to the new values and show the "Fiyatlar güncellendi." toast.
- **Offline:** everything works from cache. The status chip and "Bağlantı yok" signal it. New transactions are marked pending; on reconnect they clear and a toast says "Bağlantı geldi — bekleyen işlemler senkronize edildi."
- **Validation:** runs on save. The first error is shown in the error box. Borders on invalid quantity or price fields turn `negative`.

### Motion & haptics (also in Overview §F)

| Moment | Motion | Timing | Haptic |
|---|---|---|---|
| Unit switch | thumb slides; total counts from 0.82×target | 280ms thumb, 450ms count, easeOutCubic | `selectionClick` |
| Price refresh | ↻ spin, values pulse; then count old→new | 900ms/turn, 1.1s pulse, 700ms count | `lightImpact` on done |
| Pull to refresh | rubber band, tick at threshold | 72dp, spring on release | `selectionClick` at threshold |
| Save transaction | new row flashes gold → transparent; toast ✓ pops | 1.6s flash; ✓ 320ms, overshoot 1.15, 80ms delay | `mediumImpact` |
| Validation error | error box shakes ±4px | 240ms | `heavyImpact` |
| Confirm sheet | slide up 16dp + fade, scrim fades | 220ms easeOut | `lightImpact`; `heavyImpact` if destructive |
| Chart range / mode | crossfade path, end dot glides | 200ms easeInOut | `selectionClick` |
| Offline → online | chip colour transition, pending marks fade | 300 / 200ms | none |

Respect `MediaQuery.disableAnimations`: numbers jump straight to the new value, sheets only fade, and pulse and shake are turned off.

## State (suggested Riverpod / Bloc slices)
- `auth`: user, status (signedOut / signingIn / signedIn / expired).
- `prefs`: unit (`TRY | USD | XAU`), theme (`system | light | dark`, though the mock only toggles light and dark), chart range, chart mode (nominal or real).
- `holdings`: a Firestore stream. Each holding has `{id, instrument, txs[]}` for market types, or `{bank, principal, rate, start, term, note}` for deposits. Each transaction has `{id, date, side, qty, price, fee, note, pendingSync}`.
- `prices`: a snapshot `{instrument → priceTRY, ts}`, plus a per-instrument failure flag and the last-known fallback; `isStale` when older than 24h.
- `priceHistory`: daily snapshots per instrument, used by both charts.
- `tufe`: `{YYYY-MM → index}`, shared and admin-writable.
- `connectivity`: online or offline.
- Everything derived (totals, gains, real gains, chart series, allocation) is computed from these slices following spec §8. Memoise per (unit, range, mode).

## Design tokens
See `tokens.json` (light and dark colours, type scale, spacing, radii, sizes, shadows, motion, haptics) and `flutter/birikim_theme.dart`.

Key sizes:
- **Touch targets:** ≥ 44.
- **Heights:** primary button 54; input 52; segmented control 36 (unit) / 40 (auth) / 42 (buy-sell); FAB 56.
- **Radii:** card 18, row-card 16, button 14, input and segment 12, chip 6, sheet 24, widget 28.

## Assets
- **Fonts:** Newsreader and Hanken Grotesk (Google Fonts, OFL), both covering Turkish glyphs (ğ ş ı İ ç ö ü).
- **Logo:** placeholder only (gold circle with a serif "B"). A real app icon and wordmark are still needed.
- **Wallpaper:** the widget mock uses a striped placeholder.
- **Icons:** none. Text glyphs only (← › ↻ + ✓ •).

## Sample data in the prototype
The prototype's data reads as if today were 21.10.2026.

| Holding | Purchases | Notes |
|---|---|---|
| Çeyrek altın | 4 on 12.03.2025 @ 5.650; 2 on 02.11.2025 @ 9.080 | |
| Gram altın | 10 g on 15.09.2024 @ 2.950; 5 g on 10.02.2026 @ 5.900 | |
| USD | 3.000 on 01.06.2024 @ 32,30; 2.000 on 20.08.2025 @ 40,90 | sold 500 on 14.05.2026 @ 45,20 |
| BTC | 0,015 on 20.01.2025 @ 3.600.000 | fee 150 |
| Akbank deposit | 150.000 ₺ @ 42 % | 92 days from 15.08.2026 |
| TL cash | 25.000 ₺ | |

This gives a total of **633.669,38 ₺**: nominal **+30,7 %**, real **−0,9 %**. The TÜFE (inflation) index values are synthetic, from Jan 2024 to Sep 2026. Prices and history are synthetic too.

## Deviations from the functional spec
- **Spec F1 example:** buys a çeyrek at 4.150 ₺ (12.03.2025). The mock uses **5.650 ₺** so it is consistent with the gram price on that date. Use whatever the real price data says.
- **Theme:** a "Koyu tema" toggle was added under Settings › Görünüm. The spec has no theme setting; consider System / Açık / Koyu.
- **Widgets:** home-screen widgets are new. The spec lists notifications as out of scope, but says nothing about widgets.
- **Pull to refresh:** represented by the ↻ button in the mock. Implement both.

## Open questions for build
- The real app icon and wordmark.
- Whether the dashboard should show a skeleton on cold start with no cache. The spec describes holdings with cost basis only and values unavailable; that is not mocked.
- The per-holding real-gain method for partially sold holdings. The mock uses value − Σ restated net flows of that holding.

## Files
- `prototype/Birikim.dc.html`: the interactive prototype, with all screens, states, calculations and motion. Tweaks: `theme`, `scenario` (Normal / Boş portföy / Çevrimdışı / Fiyatlar eski / Tek fiyat hatası / Reel veri yok), `startScreen`, `isAdmin`. It also accepts a `preset` prop (e.g. `detail-deposit`, `tx-sell-over`) used by the overview.
- `prototype/Birikim Overview.dc.html`: board with the main flow (A), dark theme (B), problem states (C), first-use flow F1 (D), widgets (E), and the motion and haptics table (F).
- `prototype/Birikim Widgets.dc.html`: widgets and the widget config screen.
- `prototype/support.js`: runtime needed to open the prototypes.
- `tokens.json`: all design tokens.
- `flutter/birikim_theme.dart`: a starting `ThemeExtension`, radii, motion constants and text helpers.
