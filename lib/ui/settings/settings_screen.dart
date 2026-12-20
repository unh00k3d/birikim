import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/app_config.dart';
import '../../core/format/tr_format.dart';
import '../../core/theme/birikim_theme.dart';
import '../../domain/models/display_unit.dart';
import '../dashboard/dashboard_header.dart' show refreshPricesWithFeedback;
import '../shared/birikim_card.dart';
import '../shared/birikim_row.dart';
import '../shared/birikim_segmented.dart';
import '../shared/birikim_toast.dart';
import '../shared/birikim_top_bar.dart';
import '../shared/confirm_sheet.dart';
import '../shared/portfolio_view_model.dart';
import '../shared/preferences_view_model.dart';
import '../shared/section_header.dart';
import '../shared/session_view_model.dart';
import 'account_view_model.dart';

/// S6 — Settings (design handoff "S6"): overline sections, each a card of
/// rows, and the about footer.
///
/// Görünüm holds the default unit (US-6.1) and the theme (US-6.2). The unit is
/// the same preference the dashboard switcher sets. Veri refreshes prices and
/// shows the TÜFE coverage and the sources (US-6.3). Hesap (US-6.4, 6.5) is
/// only there with an account; the memory and sqlite backends have none.
/// The design's Yönetici section is left out: TÜFE is updated by the monthly
/// GitHub Action, nobody edits it in the app.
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
                    HapticFeedback.selectionClick(); // as the S2 unit switcher
                    prefs.setUnit(u);
                    showBirikimToast(context, 'Varsayılan birim: ${u.label}');
                  },
                ),
              BirikimSettingRow(
                title: 'Tema',
                // Full width under the title when it doesn't fit beside it.
                trailing: BirikimSegmented(
                  segments: _themes,
                  selected: prefs.themeMode,
                  onChanged: prefs.setThemeMode,
                  height: _themeHeight,
                ),
                trailingWidth: _themeWidth,
              ),
            ],
          ),
          const SectionHeader(title: 'Veri', padding: _headerPad),
          const _DataSection(),
          if (!(context.watch<SessionViewModel>().user?.isLocal ?? true)) ...[
            const SectionHeader(title: 'Hesap', padding: _headerPad),
            const _AccountSection(),
          ],
          Padding(
            padding: _footerPad,
            child: Text(_about, style: ui(12, FontWeight.w400, c.inkFaint, height: 1.45)),
          ),
        ],
      ),
    );
  }
}

/// Fiyatları şimdi yenile · Enflasyon verisi · Veri kaynakları.
class _DataSection extends StatelessWidget {
  const _DataSection();

  @override
  Widget build(BuildContext context) {
    final p = context.watch<PortfolioViewModel>();
    final tufe = p.tufe;
    return BirikimRowCard(
      children: [
        BirikimSettingRow(
          title: 'Fiyatları şimdi yenile',
          value: _priceTime(p),
          onTap: () => refreshPricesWithFeedback(context),
        ),
        BirikimSettingRow(
          title: 'Enflasyon verisi',
          subtitle: tufe.isEmpty
              ? null
              : '${n0(tufe.months.length)} aylık endeks · ilk ay ${monthName(tufe.firstMonth!)}',
          value: tufe.isEmpty ? '—' : 'TÜFE: ${monthName(tufe.latestMonth!)}',
        ),
        const BirikimSettingRow(title: 'Veri kaynakları', subtitle: _sources),
      ],
    );
  }

  /// When the shown prices were fetched: the time today, else day and time.
  static String _priceTime(PortfolioViewModel p) {
    if (p.refreshing) return '…';
    if (!p.hasPrices) return '—';
    final at = p.priceSnapshot.asOf;
    return DateUtils.isSameDay(at, DateTime.now()) ? time(at) : shortDateTime(at);
  }
}

/// Name and email · Şifre değiştir · Çıkış yap · Hesabı ve tüm verileri sil.
class _AccountSection extends StatelessWidget {
  const _AccountSection();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AccountViewModel>();
    final user = vm.user;
    final named = user.displayName.trim().isNotEmpty;
    VoidCallback? unlessBusy(Future<void> Function() action) => vm.busy ? null : action;

    return BirikimRowCard(
      children: [
        BirikimSettingRow(
          title: named ? user.displayName : user.email,
          subtitle: named ? user.email : null,
        ),
        if (user.hasPassword)
          BirikimSettingRow(
            title: 'Şifre değiştir',
            value: '›',
            onTap: unlessBusy(() async {
              final r = await vm.sendPasswordReset();
              if (context.mounted) showBirikimToast(context, r.message, success: r.ok);
            }),
          ),
        BirikimSettingRow(
          title: 'Çıkış yap',
          onTap: unlessBusy(() async {
            final sure = await showConfirmSheet(
              context,
              title: 'Çıkış yapılsın mı?',
              body: 'Verileriniz bulutta kalır.',
              confirmLabel: 'Çıkış yap',
              destructive: false,
            );
            if (!sure) return;
            final error = await vm.signOut();
            if (error != null && context.mounted) {
              showBirikimToast(context, error, success: false);
            }
          }),
        ),
        BirikimSettingRow(
          title: 'Hesabı ve tüm verileri sil',
          titleColor: context.colors.negative,
          onTap: unlessBusy(() async {
            final sure = await showConfirmSheet(
              context,
              title: 'Hesap kalıcı olarak silinsin mi?',
              body:
                  'Tüm varlıklarınız, işlemleriniz ve tercihleriniz tüm cihazlardan silinir. '
                  'Bu işlem geri alınamaz. Onaylamak için SİL yazın.',
              confirmLabel: 'Hesabı sil',
              confirmWord: 'SİL',
            );
            if (!sure) return;
            final error = await vm.deleteAccount();
            if (error != null && context.mounted) {
              showBirikimToast(context, error, success: false);
            }
          }),
        ),
      ],
    );
  }
}

const _sources =
    'Altın ve döviz: Truncgil · Kripto: CoinGecko · Fon: TEFAS · Hisse: İş Yatırım · '
    'Enflasyon: TCMB / TÜİK';

const _unitHint = 'Varsayılan birim — tüm tutarlar bu birimde gösterilir';
const _about =
    'Birikim ${AppConfig.version} · Kişisel birikim ve enflasyon takip uygulaması. '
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
const _headerPad = EdgeInsets.fromLTRB(4, 10 + BirikimSpace.gridGap, 4, BirikimSpace.labelGap);
const _footerPad = EdgeInsets.fromLTRB(4, 24, 4, 16);

// The theme control sits where the row's value goes; 28 dp segments keep the
// row close to the height of its neighbours.
const _themeWidth = 216.0, _themeHeight = 28.0;
