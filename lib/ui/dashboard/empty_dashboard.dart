import 'package:flutter/material.dart';

import '../../core/routing/routes.dart';
import '../../core/theme/birikim_theme.dart';
import '../shared/birikim_button.dart';
import '../shared/text_scale.dart';

/// S2 with no holdings yet (US-2.9): what the app does, three steps and the
/// way in. Replaces the hero, cards and lists; no zero-filled figures.
class EmptyDashboard extends StatelessWidget {
  const EmptyDashboard({super.key});

  static const _steps = [
    'Bir varlık türü seçin',
    'İlk alışınızı kaydedin',
    'Nominal ve reel getirinizi görün',
  ];

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // Gold numerals reach only 3.1:1 on the light paper; the dark gold of
    // the gold tint text keeps the hue at 5.7:1. Dark gold already passes.
    final numeral = Theme.of(context).brightness == Brightness.light ? c.goldTintInk : c.gold;
    final line = BorderSide(color: c.border);
    return Padding(
      padding: const EdgeInsets.fromLTRB(_padX, _padTop, _padX, 0),
      child: Column(
        spacing: BirikimSpace.stack,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Tüm birikiminiz, tek bir toplamda.',
            style: display(34, c.ink, height: 1.1, ls: -0.01),
            // Already large; past 150 % "birikiminiz" no longer fits a line.
            textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: largeTextScale),
          ),
          Text(
            'Çeyrek altınınızı, dolarınızı, mevduatınızı ekleyin. Birikim canlı fiyatlarla '
            'toplamı hesaplar ve kazancınızın enflasyondan sonra gerçekten ne kadar olduğunu '
            'gösterir.',
            style: ui(16, FontWeight.w400, c.inkMuted, height: 1.5),
          ),
          DecoratedBox(
            decoration: BoxDecoration(border: Border(top: line)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, step) in _steps.indexed)
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: _stepPadY),
                    decoration: BoxDecoration(border: Border(bottom: line)),
                    child: Row(
                      spacing: _stepGap,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        SizedBox(
                          width: _numeralWidth,
                          child: Text('${i + 1}', style: display(18, numeral)),
                        ),
                        Expanded(child: Text(step, style: ui(15, FontWeight.w500, c.ink))),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          BirikimButton(
            label: 'İlk varlığınızı ekleyin',
            onPressed: () => Navigator.pushNamed(context, Routes.addHolding),
          ),
        ],
      ),
    );
  }
}

/// "+ Varlık ekle" (handoff S2 item 10): 56 dp, `ink` fill, the "+" in
/// `goldSoft`, with the FAB shadow. Opens S4.
class AddHoldingFab extends StatefulWidget {
  const AddHoldingFab({super.key});

  @override
  State<AddHoldingFab> createState() => _AddHoldingFabState();
}

class _AddHoldingFabState extends State<AddHoldingFab> {
  bool _pressed = false;

  void _press(bool v) {
    if (v != _pressed) setState(() => _pressed = v);
  }

  void _open() => Navigator.pushNamed(context, Routes.addHolding);

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      label: 'Varlık ekle',
      onTap: _open,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _open,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: AnimatedScale(
          scale: _pressed ? _pressedScale : 1,
          duration: BirikimMotion.of(context, _pressDuration),
          child: Container(
            height: BirikimSize.fab,
            padding: const EdgeInsets.only(left: _fabPadLeft, right: _fabPadRight),
            decoration: BoxDecoration(
              color: c.ink,
              borderRadius: BorderRadius.circular(BirikimRadius.fab),
              boxShadow: const [_fabShadow],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: BirikimSpace.gridGap,
              children: [
                Text('+', style: ui(24, FontWeight.w400, c.goldSoft, height: 1)),
                Text('Varlık ekle', style: ui(15, FontWeight.w600, c.onInk)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Prototype empty state and FAB values without a token of their own.
const _padTop = 28.0, _padX = 4.0;
const _stepPadY = 14.0, _stepGap = 14.0, _numeralWidth = 18.0;
const _fabPadLeft = 18.0, _fabPadRight = 22.0;
const _pressedScale = 0.97;
const _pressDuration = Duration(milliseconds: 100);

/// tokens.json `shadow.fab`: 0 10px 24px rgba(29,27,23,0.28).
const _fabShadow = BoxShadow(color: Color(0x471D1B17), offset: Offset(0, 10), blurRadius: 24);
