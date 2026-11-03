# Birikim — product brief

## Birikim: Kişisel Birikim ve Enflasyon Takip Uygulaması

Birikim, altın, döviz, kripto, vadeli mevduat ve TL nakit gibi farklı
varlıklarda tutulan birikimleri tek bir uygulamada toplayan ve güncel
fiyatlarla toplam değeri gösteren bir mobil uygulamadır. Kullanıcı servetini
TL, dolar veya gram altın cinsinden görebilir; uygulama nominal getirinin
yanında enflasyondan arındırılmış gerçek getiriyi de göstererek birikimin
gerçekten değer kazanıp kazanmadığını ortaya koyar. Veriler Firebase ile
cihazlar arasında senkronize edilir ve uygulama internet olmadan da son
kaydedilen fiyatlarla çalışır.

## Problem

Households in Turkey keep savings in several stores of value at once — gold
coins, dollars, a time deposit, some crypto. Bank apps show one account at a
time and only **nominal** returns. Nobody shows the **total**, in a stable unit,
and whether it **beat inflation** (TÜFE). A portfolio that went from 450.000 ₺
to 598.000 ₺ looks like +33 %, but after 43 % inflation it actually lost
purchasing power.

## Who it's for

Individuals who hold mixed savings and are not finance professionals.

## What it does

1. One **total** for gold, FX, investment funds, stocks, crypto, deposits and TL cash at live prices.
2. Shown in **₺, $ or grams of gold** — the whole app switches.
3. **Nominal vs real** gain (after TÜFE), side by side.
4. Buy/sell records with average cost, realised and unrealised gain.
5. Charts: value over time vs net invested, allocation, per-instrument price.
6. **Cloud sync** across devices (Firebase) and **offline** use (sqflite + Firestore cache).

## Not in scope

Budgeting / expense tracking, taxes, notifications, multiple portfolios,
sharing (later: family portfolio).

## Technology → where it's used

| Area | Birikim |
|---|---|
| Navigation | 6 screens, named routes (`docs/05-architecture.md`) |
| API / JSON | Truncgil, CoinGecko, Frankfurter, TEFAS, İş Yatırım |
| Local DB | sqflite (prices, history) + SharedPreferences |
| Firebase | Auth, Firestore (sync, offline, security rules, shared price cache, shared inflation data) |
| Animation | unit switch, count-up numbers, chart transitions, toasts, sheets |
| MVVM | Provider ViewModels, pure-Dart domain layer with unit tests |
| Offline / online | Firestore offline writes with pending marks, cached prices |

## Documents

- `02-functional-spec.md` — behaviour and calculations
- `design/design-handoff.md` — visual design (+ screenshots, prototype, tokens)
- `03-user-stories.md` — backlog with acceptance criteria
- `04-storyboard.md` — user flows frame by frame
- `05-architecture.md`, `06-data-model.md`, `07-external-apis.md` — technical design
- `08-roadmap.md` — stages and tasks
- `09-setup.md` — how to run
