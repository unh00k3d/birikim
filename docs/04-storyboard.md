# Storyboard

The main user flows, frame by frame, using the design screenshots. Each frame
lists the stories it covers (`docs/03-user-stories.md`). The interactive version
is `docs/design/prototype/Birikim.dc.html` (open in Chrome); the pan/zoom board
of every screen is `Birikim Overview.dc.html`.

**Visual version:** [`storyboard.html`](storyboard.html) (open in a browser), exported as
`storyboard.png` and `storyboard.pdf` (A3). Edit the
`FLOWS` / `STORIES` arrays at the bottom of the HTML to change it.

## Screen map

```mermaid
flowchart LR
  S1[S1 Giriş / Kayıt] -->|giriş| S2[S2 Dashboard]
  S2 -->|varlığa dokun| S3[S3 Varlık detayı]
  S2 -->|+ Varlık ekle| S4[S4 Varlık ekle]
  S2 -->|Ayarlar| S6[S6 Ayarlar]
  S4 -->|altın / döviz / kripto| S5[S5 İşlem formu]
  S4 -->|TL nakit| S5
  S4 -->|mevduat| DF[Mevduat formu]
  DF --> S3
  S3 -->|Alış / Satış ekle, işleme dokun| S5
  S3 -->|koşulları düzenle| DF
  S5 -->|Kaydet| S3
  S3 -->|Varlığı sil| S2
  S6 -->|Çıkış / Hesabı sil| S1
```

---

## F1 — First use (new user → first holding)

| # | Frame | What happens | Stories |
|---|---|---|---|
| 1 | ![](design/screens/02-S1-signup.png) | Elif creates an account. | US-1.1 |
| 2 | ![](design/screens/30-state-empty.png) | Empty dashboard explains the app; she taps "İlk varlığınızı ekleyin". | US-2.9 |
| 3 | ![](design/screens/08-S4-add-type.png) | Picks *Altın ve madenler*. | US-4.1 |
| 4 | ![](design/screens/09-S4-add-gold.png) | Picks *Çeyrek altın* (live price shown). | US-4.2 |
| 5 | ![](design/screens/40-F1-step5-first-buy.png) | Enters 4 pieces on 12.03.2025; price pre-filled, she overrides with the jeweller's price. | US-5.1, US-5.2 |
| 6 | ![](design/screens/41-F1-step6-first-detail.png) | Lands on the new holding's detail. | US-3.1, US-3.3 |
| 7 | ![](design/screens/42-F1-step7-first-dashboard.png) | Back on the dashboard: total, gains, allocation populated. | US-2.1, US-2.3 |

## F2 — Daily check

| # | Frame | What happens | Stories |
|---|---|---|---|
| 1 | ![](design/screens/04-S2-dashboard.png) | App opens instantly with last values; prices refresh in the background; chip shows "Fiyatlar: 14:02 · canlı". | US-2.1, US-2.4, US-2.5 |
| 2 | ![](design/screens/33-state-stale-prices.png) | If the last refresh is > 24 h old the chip warns. | US-2.4 |
| 3 | ![](design/screens/34-state-price-failed-dashboard.png) | If one source fails only that holding is flagged. | US-2.4 |

## F3 — Switch unit

| # | Frame | What happens | Stories |
|---|---|---|---|
| 1 | ![](design/screens/04-S2-dashboard.png) | Elif taps *Gram altın*: thumb slides, total counts up, every figure (gains, chart, list) is re-expressed in grams. Remembered next launch. | US-2.2 |

## F4 — Sell part of a holding

| # | Frame | What happens | Stories |
|---|---|---|---|
| 1 | ![](design/screens/06-S3-detail-usd.png) | Opens *ABD doları*, taps "Satış ekle". | US-3.1 |
| 2 | ![](design/screens/13-S5-sell.png) | Enters 500 USD; sees "O tarihte elde" and the realised gain preview. | US-5.3 |
| 3 | ![](design/screens/37-state-oversell-error.png) | Trying to sell more than held is blocked. | US-5.4 |

## F5 — Offline entry

| # | Frame | What happens | Stories |
|---|---|---|---|
| 1 | ![](design/screens/31-state-offline.png) | No connection: chip says offline, cached data shown. | US-2.10 |
| 2 | ![](design/screens/32-state-offline-pending-tx.png) | She adds a buy; it shows "Senkronizasyon bekliyor"; on reconnect it syncs and a toast confirms. | US-5.5 |

## F6 — Second device

Elif signs in on another phone → identical portfolio; a change on one device
appears on the other within seconds (Firestore real-time listeners). Stories:
US-1.2, US-2.8, US-3.3.

## F7 — A new inflation month arrives

| # | Frame | What happens | Stories |
|---|---|---|---|
| 1 | ![](design/screens/36-state-real-unavailable.png) | A holding bought after the last known month: real figures show "Hesaplanamıyor", never a fake number. | US-2.3 |
| 2 | — | Early in the month the scheduled update adds the new TÜFE month for everyone. | US-6.6 |
| 3 | ![](design/screens/14-S6-settings.png) | Ayarlar › Veri shows the new coverage ("TÜFE: Ekim 2026"); real returns are recalculated. | US-6.3 |

## F8 — Deposit lifecycle

| # | Frame | What happens | Stories |
|---|---|---|---|
| 1 | ![](design/screens/11-S4-deposit-form.png) | Adds a 92-day deposit; sees maturity and final value live. | US-4.3 |
| 2 | ![](design/screens/07-S3-detail-deposit.png) | Detail shows progress, accrued interest, days left. | US-3.5 |

## F9 — Leaving

| # | Frame | What happens | Stories |
|---|---|---|---|
| 1 | ![](design/screens/16-confirm-delete-holding.png) | Deleting a holding asks for confirmation. | US-3.7 |
| 2 | ![](design/screens/17-confirm-delete-account.png) | Deleting the account requires typing SİL. | US-6.5 |
