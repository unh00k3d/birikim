// Birikim design tokens in Flutter. Values mirror docs/design/tokens.json.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../format/tr_format.dart' as f;

@immutable
class BirikimColors extends ThemeExtension<BirikimColors> {
  final Color bg, surface, surfaceHighlight, track, border, borderInput, divider;
  final Color ink, inkSecondary, inkMuted, inkFaint, placeholder, onInk;
  final Color gold, goldSoft, goldTint, goldTintInk, goldInk, goldBorder, link;
  final Color positive, positiveBg, positiveInk, negative, negativeBg, negativeInk;
  final Color sheetHandle, scrim;

  const BirikimColors({
    required this.bg,
    required this.surface,
    required this.surfaceHighlight,
    required this.track,
    required this.border,
    required this.borderInput,
    required this.divider,
    required this.ink,
    required this.inkSecondary,
    required this.inkMuted,
    required this.inkFaint,
    required this.placeholder,
    required this.onInk,
    required this.gold,
    required this.goldSoft,
    required this.goldTint,
    required this.goldTintInk,
    required this.goldInk,
    required this.goldBorder,
    required this.link,
    required this.positive,
    required this.positiveBg,
    required this.positiveInk,
    required this.negative,
    required this.negativeBg,
    required this.negativeInk,
    required this.sheetHandle,
    required this.scrim,
  });

  static const light = BirikimColors(
    bg: Color(0xFFF6F3EC),
    surface: Color(0xFFFFFDF8),
    surfaceHighlight: Color(0xFFFBF6EA),
    track: Color(0xFFECE7DC),
    border: Color(0xFFE2DCCF),
    borderInput: Color(0xFFDDD6C8),
    divider: Color(0xFFEFEAE0),
    ink: Color(0xFF1D1B17),
    inkSecondary: Color(0xFF3D3830),
    inkMuted: Color(0xFF5F594E),
    inkFaint: Color(0xFF746D60),
    placeholder: Color(0xFFA39C8E),
    onInk: Color(0xFFF6F3EC),
    gold: Color(0xFFB0832F),
    goldSoft: Color(0xFFE3CFA0),
    goldTint: Color(0xFFF1E6CC),
    goldTintInk: Color(0xFF7A5A1E),
    goldInk: Color(0xFF5E4415),
    goldBorder: Color(0xFFEADFC6),
    link: Color(0xFF8A6420),
    positive: Color(0xFF2F6E4A),
    positiveBg: Color(0xFFE3EDE4),
    positiveInk: Color(0xFF2B5E40),
    negative: Color(0xFFA8432E),
    negativeBg: Color(0xFFF5E3DC),
    negativeInk: Color(0xFF8A3523),
    sheetHandle: Color(0xFFD6CFC1),
    scrim: Color(0x6B14130F),
  );

  static const dark = BirikimColors(
    bg: Color(0xFF15140F),
    surface: Color(0xFF1F1D18),
    surfaceHighlight: Color(0xFF262219),
    track: Color(0xFF2A2721),
    border: Color(0xFF34302A),
    borderInput: Color(0xFF3D3931),
    divider: Color(0xFF2A2722),
    ink: Color(0xFFEDE8DC),
    inkSecondary: Color(0xFFD2CBBD),
    inkMuted: Color(0xFFADA597),
    inkFaint: Color(0xFF968F81),
    placeholder: Color(0xFF6E675B),
    onInk: Color(0xFF15140F),
    gold: Color(0xFFC99A45),
    goldSoft: Color(0xFF6E5733),
    goldTint: Color(0xFF3A3020),
    goldTintInk: Color(0xFFE6D2A4),
    goldInk: Color(0xFFE6D2A4),
    goldBorder: Color(0xFF3D3424),
    link: Color(0xFFD9AE5C),
    positive: Color(0xFF74C394),
    positiveBg: Color(0xFF1D3326),
    positiveInk: Color(0xFF93CBA6),
    negative: Color(0xFFE8907A),
    negativeBg: Color(0xFF3B231D),
    negativeInk: Color(0xFFEE9E89),
    sheetHandle: Color(0xFF3D3931),
    scrim: Color(0x8C000000),
  );

  /// Gain/loss colour: null → inkFaint, < 0 → negative, else positive. [v]
  /// is first rounded to the [decimals] it is shown with (2 for money, 3
  /// for a fraction shown as a percent), so float noise like −1e-13 that
  /// reads `+0,00` isn't coloured as a loss.
  Color gain(num? v, {int decimals = 2}) =>
      v == null ? inkFaint : (f.roundHalfUp(v, decimals) < 0 ? negative : positive);

  @override
  BirikimColors copyWith() => this;

  @override
  BirikimColors lerp(ThemeExtension<BirikimColors>? other, double t) =>
      t < .5 ? this : (other as BirikimColors);
}

extension BirikimThemeContext on BuildContext {
  BirikimColors get colors => Theme.of(this).extension<BirikimColors>()!;
}

class AssetTypeColors {
  static const gold = Color(0xFFC29A4F);
  static const fx = Color(0xFF3F7A68);
  static const fund = Color(0xFF407E91);
  static const stock = Color(0xFF955A6D);
  static const crypto = Color(0xFF55609A);
  static const deposit = Color(0xFFB26A55);
  static const cash = Color(0xFFBAB3A6);
}

class BirikimSpace {
  static const screenX = 20.0, stack = 18.0, cardPad = 16.0, rowPadY = 14.0, rowPadX = 16.0;
  static const fieldGap = 12.0, gridGap = 10.0, labelGap = 6.0, inputPadX = 14.0;
}

class BirikimSize {
  static const buttonPrimary = 54.0, input = 52.0, segment = 36.0, iconButton = 40.0;
  static const backButton = 44.0, fab = 56.0, minTouch = 44.0, topBar = 56.0;
}

class BirikimRadius {
  static const chip = 6.0, segmentInner = 9.0, input = 12.0, button = 14.0, row = 16.0;
  static const segment = 12.0;
  static const card = 18.0, sheet = 24.0, fab = 28.0, widget = 28.0;
}

class BirikimMotion {
  static const unitThumb = Duration(milliseconds: 280);
  static const countUpUnit = Duration(milliseconds: 450);
  static const countUpValue = Duration(milliseconds: 700);
  static const refreshSpin = Duration(milliseconds: 900);
  static const refreshPulse = Duration(milliseconds: 1100);
  static const sheet = Duration(milliseconds: 220);
  static const toastIn = Duration(milliseconds: 200);
  static const checkPop = Duration(milliseconds: 320);
  static const rowFlash = Duration(milliseconds: 1600);
  static const shake = Duration(milliseconds: 240);
  static const toastDwell = Duration(milliseconds: 2600);

  /// Chart range, mode or data change: the path crossfades, the end dot glides.
  static const chart = Duration(milliseconds: 200);

  /// Status chip colour change, e.g. offline → online.
  static const chip = Duration(milliseconds: 300);

  /// A "Senkronizasyon bekliyor" mark fading out once the change synced.
  static const pendingFade = Duration(milliseconds: 200);
  static const thumbCurve = Cubic(0.2, 0.8, 0.2, 1);
  static const popCurve = Cubic(0.3, 1.4, 0.5, 1);
  static const countCurve = Curves.easeOutCubic;
  static const chartCurve = Curves.easeInOut;

  /// [duration], or zero when the system asks for reduced motion
  /// (`MediaQuery.disableAnimations`): changes then show at once.
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

/// Font families bundled in assets/fonts (no runtime download).
class BirikimFonts {
  static const display = 'Newsreader';
  static const ui = 'HankenGrotesk';
}

/// Newsreader — numbers that matter, screen titles, wordmark.
TextStyle display(double size, Color c, {double? height, double ls = 0}) => TextStyle(
  fontFamily: BirikimFonts.display,
  fontSize: size,
  fontWeight: FontWeight.w400,
  color: c,
  height: height,
  letterSpacing: size * ls,
  fontFeatures: const [FontFeature.tabularFigures()],
);

/// Hanken Grotesk — all UI text.
TextStyle ui(double size, FontWeight w, Color c, {double? height}) => TextStyle(
  fontFamily: BirikimFonts.ui,
  fontSize: size,
  fontWeight: w,
  color: c,
  height: height,
  fontFeatures: const [FontFeature.tabularFigures()],
);

ThemeData birikimTheme(Brightness b) {
  final c = b == Brightness.dark ? BirikimColors.dark : BirikimColors.light;
  // Material widgets we don't restyle (date picker, selection handles,
  // progress indicators) read these roles, so map them to the tokens instead
  // of the seed's tonal palette, which tints dark surfaces purple-brown.
  final scheme = ColorScheme.fromSeed(seedColor: c.gold, brightness: b).copyWith(
    primary: c.ink,
    onPrimary: c.onInk,
    secondary: c.gold,
    onSecondary: c.onInk,
    surface: c.surface,
    onSurface: c.ink,
    onSurfaceVariant: c.inkMuted,
    surfaceTint: Colors.transparent,
    surfaceContainerHigh: c.surface,
    surfaceContainerHighest: c.track,
    outline: c.borderInput,
    outlineVariant: c.divider,
    error: c.negative,
    onError: c.onInk,
    scrim: c.scrim,
  );
  final dayColor = WidgetStateProperty.resolveWith<Color?>((s) {
    if (s.contains(WidgetState.selected)) return c.onInk;
    if (s.contains(WidgetState.disabled)) return c.placeholder;
    return c.ink;
  });
  return ThemeData(
    brightness: b,
    scaffoldBackgroundColor: c.bg,
    colorScheme: scheme,
    fontFamily: BirikimFonts.ui,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: c.ink,
      selectionColor: c.goldSoft.withValues(alpha: 0.6),
      selectionHandleColor: c.gold,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: c.gold, linearTrackColor: c.track),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(BirikimRadius.card)),
      headerForegroundColor: c.ink,
      headerHelpStyle: ui(13, FontWeight.w500, c.inkMuted),
      headerHeadlineStyle: display(30, c.ink),
      dividerColor: c.divider,
      weekdayStyle: ui(13, FontWeight.w600, c.inkMuted),
      dayForegroundColor: dayColor,
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.ink : null,
      ),
      todayForegroundColor: dayColor,
      todayBackgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.ink : null,
      ),
      todayBorder: BorderSide(color: c.gold),
      yearForegroundColor: dayColor,
      yearBackgroundColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? c.ink : null,
      ),
      cancelButtonStyle: TextButton.styleFrom(foregroundColor: c.link),
      confirmButtonStyle: TextButton.styleFrom(foregroundColor: c.link),
    ),
    extensions: [c],
  );
}

/// Status and navigation bar icons that stay readable on the app's own
/// background: they follow the theme the app shows (Açık / Koyu), not the
/// system setting, so a dark app on a light phone doesn't get dark icons.
/// The navigation bar is filled with the app's `bg` where Android still
/// draws it (before edge-to-edge), so its icons never sit on the system's
/// own, possibly opposite, background.
SystemUiOverlayStyle birikimSystemBars(Brightness b) {
  final light = b == Brightness.light;
  final c = light ? BirikimColors.light : BirikimColors.dark;
  return SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: light ? Brightness.dark : Brightness.light,
    statusBarBrightness: b, // iOS: the bar's background brightness
    systemNavigationBarColor: c.bg,
    systemNavigationBarDividerColor: c.bg,
    systemNavigationBarIconBrightness: light ? Brightness.dark : Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );
}
