import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/birikim_theme.dart';
import '../../domain/models/display_unit.dart';
import '../shared/birikim_card.dart';
import '../shared/birikim_row.dart';
import '../shared/birikim_segmented.dart';
import '../shared/birikim_toast.dart';
import '../shared/birikim_top_bar.dart';
import '../shared/preferences_view_model.dart';
import '../shared/section_header.dart';
import '../shared/text_scale.dart';

/// S6 — Settings (design handoff "S6"): overline sections, each a card of
/// rows, and the about footer.
///
/// Görünüm holds the default unit (US-6.1) and the theme (US-6.2). The unit is
/// the same preference the dashboard switcher sets.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final prefs = context.watch<PreferencesViewModel>();
    final c = context.colors;

    return Scaffold(
      appBar: const BirikimTopBar(title: 'Ayarlar'),
      body: ListView(
        padding: _contentPad,
        children: [
          const SectionHeader(title: 'Görünüm', padding: _firstHeaderPad),
          BirikimRowCard(
            children: [
              for (final u in DisplayUnit.values)
                BirikimSettingRow(
                  title: u.label,
                  subtitle: u == DisplayUnit.tryLira ? _unitHint : null,
                  value: u == prefs.unit ? '✓' : null,
                  selected: u == prefs.unit,
                  onTap: () {
                    if (u == prefs.unit) return; // nothing changes, nothing to say
                    prefs.setUnit(u);
                    showBirikimToast(context, 'Varsayılan birim: ${u.label}');
                  },
                ),
              BirikimSettingRow(
                title: 'Tema',
                // Full width under the title with large text.
                trailing: SizedBox(
                  width: isLargeText(context) ? null : _themeWidth,
                  child: BirikimSegmented(
                    segments: _themes,
                    selected: prefs.themeMode,
                    onChanged: prefs.setThemeMode,
                    height: _themeHeight,
                  ),
                ),
              ),
            ],
          ),
          // TODO(stage 5): Veri (5.09) and Hesap (5.08) sections.
          Padding(
            padding: _footerPad,
            child: Text(_about, style: ui(12, FontWeight.w400, c.inkFaint, height: 1.45)),
          ),
        ],
      ),
    );
  }
}

const _unitHint = 'Varsayılan birim — tüm tutarlar bu birimde gösterilir';
const _about =
    'Birikim 1.0.0 · Kişisel birikim ve enflasyon takip uygulaması. '
    'Gösterilen değerler bilgi amaçlıdır, yatırım tavsiyesi değildir.';

/// Spec: System / Açık / Koyu, in place of the design's "Koyu tema" toggle.
const _themes = [
  BirikimSegment(ThemeMode.system, 'Sistem'),
  BirikimSegment(ThemeMode.light, 'Açık'),
  BirikimSegment(ThemeMode.dark, 'Koyu'),
];

// Prototype layout: 4/20/40 around the list, sections 10 dp apart plus the
// 8 dp grid gap, overline 4 dp in from the card edge.
const _contentPad = EdgeInsets.fromLTRB(BirikimSpace.screenX, 4, BirikimSpace.screenX, 40);
const _firstHeaderPad = EdgeInsets.fromLTRB(4, 10, 4, BirikimSpace.labelGap);
const _footerPad = EdgeInsets.fromLTRB(4, 24, 4, 16);

// The theme control sits where the row's value goes; 28 dp segments keep the
// row close to the height of its neighbours.
const _themeWidth = 216.0, _themeHeight = 28.0;
