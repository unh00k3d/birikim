import 'package:flutter/material.dart';

import '../../core/format/tr_format.dart' as f;
import '../../core/theme/birikim_theme.dart';

/// State of the price snapshot shown by a [StatusChip] (design handoff S2).
enum PriceStatus {
  /// Fresh prices: "Fiyatlar: 14:02 · canlı".
  live,

  /// A refresh is running; the last values stay on screen.
  refreshing,

  /// No connection; cached data is shown.
  offline,

  /// The snapshot is older than 24 hours.
  stale,

  /// Fresh prices, but some instruments could not be priced.
  failed,
}

/// Status chip corner radius and dot size (handoff S2 "Status chip").
const _radius = 10.0;
const _dot = 7.0;

/// Colour change when the status flips, e.g. offline → online (handoff "Motion").
const _transition = Duration(milliseconds: 300);

/// Full-width price status line under the dashboard header: a coloured dot and
/// one line of 13/500 text on a tinted background. The label is built from
/// [status] and the snapshot time [pricesAt].
class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status, this.pricesAt, this.failedCount = 1})
    : assert(status == PriceStatus.refreshing || pricesAt != null);

  const StatusChip.live({super.key, required DateTime this.pricesAt})
    : status = PriceStatus.live,
      failedCount = 0;

  const StatusChip.refreshing({super.key})
    : status = PriceStatus.refreshing,
      pricesAt = null,
      failedCount = 0;

  const StatusChip.offline({super.key, required DateTime this.pricesAt})
    : status = PriceStatus.offline,
      failedCount = 0;

  const StatusChip.stale({super.key, required DateTime this.pricesAt})
    : status = PriceStatus.stale,
      failedCount = 0;

  const StatusChip.failed({super.key, required DateTime this.pricesAt, this.failedCount = 1})
    : status = PriceStatus.failed;

  final PriceStatus status;

  /// Time of the price snapshot; not used while [PriceStatus.refreshing].
  final DateTime? pricesAt;

  /// Number of instruments without a price, for [PriceStatus.failed].
  final int failedCount;

  /// The Turkish text shown in the chip.
  String get label {
    final at = pricesAt;
    return switch (status) {
      PriceStatus.live => 'Fiyatlar: ${f.time(at!)} · canlı',
      PriceStatus.refreshing => 'Fiyatlar güncelleniyor… son değerler gösteriliyor',
      PriceStatus.offline => 'Çevrimdışı · kayıtlı veriler · Fiyatlar: ${f.dateTime(at!)}',
      PriceStatus.stale => 'Fiyatlar eski · ${f.dateTime(at!)} itibarıyla',
      PriceStatus.failed =>
        'Fiyatlar: ${f.time(at!)} · ${f.n0(failedCount)} varlığın fiyatı alınamadı',
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (Color bg, Color fg, Color dot) = switch (status) {
      PriceStatus.live => (c.positiveBg, c.positiveInk, c.positive),
      PriceStatus.refreshing => (c.goldTint, c.goldInk, c.gold),
      PriceStatus.offline => (c.track, c.inkSecondary, c.inkFaint),
      PriceStatus.stale || PriceStatus.failed => (c.negativeBg, c.negativeInk, c.negative),
    };

    // Only the states that need attention are announced when they appear;
    // "canlı" and "güncelleniyor" would talk over every refresh.
    return Semantics(
      liveRegion: switch (status) {
        PriceStatus.offline || PriceStatus.stale || PriceStatus.failed => true,
        PriceStatus.live || PriceStatus.refreshing => false,
      },
      child: AnimatedContainer(
        duration: _transition,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: BirikimSpace.fieldGap),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(_radius)),
        child: Row(
          spacing: 8,
          children: [
            AnimatedContainer(
              duration: _transition,
              width: _dot,
              height: _dot,
              decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
            ),
            Expanded(
              child: AnimatedDefaultTextStyle(
                duration: _transition,
                style: ui(13, FontWeight.w500, fg, height: 1.3),
                child: Text(label),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
