import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/birikim_theme.dart';
import 'birikim_button.dart';
import 'text_scale.dart';

/// Layout values of the prototype's confirm sheet that have no shared token.
const _sheetPadding = EdgeInsets.fromLTRB(22, 22, 22, 26);
const _sheetGap = 14.0;
const _handleSize = Size(40, 4);
const _buttonHeight = 52.0;
const _buttonFontSize = 15.0;

/// The sheet rises 16 dp while fading in (tokens.json `sheetIn`).
const _slide = 16.0;

/// Shows the confirm bottom sheet (design handoff "Shared surfaces") and
/// resolves to true only when the action button is tapped. Cancelling,
/// tapping the scrim or the back gesture resolve to false.
///
/// [destructive] paints the action in `negative` (default) instead of `ink`.
/// With [confirmWord] (e.g. "SİL") a field is shown and the action stays
/// disabled until that word is typed; matching ignores surrounding spaces
/// and Turkish letter case, so "sil" counts for "SİL" but "SIL" does not.
Future<bool> showConfirmSheet(
  BuildContext context, {
  required String title,
  required String body,
  required String confirmLabel,
  String cancelLabel = 'Vazgeç',
  bool destructive = true,
  String? confirmWord,
}) async {
  if (destructive) {
    HapticFeedback.heavyImpact();
  } else {
    HapticFeedback.lightImpact();
  }
  final result = await Navigator.of(context, rootNavigator: true).push<bool>(
    _ConfirmSheetRoute(
      barrierDismissible: true,
      barrierLabel: 'Kapat',
      barrierColor: context.colors.scrim,
      transitionDuration: BirikimMotion.sheet,
      pageBuilder: (_, _, _) => _ConfirmSheet(
        title: title,
        body: body,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        destructive: destructive,
        confirmWord: confirmWord,
      ),
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(parent: animation, curve: Curves.easeOut);
        final still = MediaQuery.disableAnimationsOf(context);
        return FadeTransition(
          opacity: curved,
          child: AnimatedBuilder(
            animation: curved,
            builder: (_, child) => Transform.translate(
              offset: Offset(0, still ? 0 : _slide * (1 - curved.value)),
              child: child,
            ),
            child: child,
          ),
        );
      },
    ),
  );
  return result ?? false;
}

/// The sheet's route. Its scrim takes taps but stays out of the
/// accessibility tree: as a full-screen "Kapat" node sorted after the
/// sheet, Android put it over the sheet's buttons, so touch exploration
/// and taps by accessibility services found "Kapat" instead of "Sil".
/// "Vazgeç" and the back gesture still close the sheet.
class _ConfirmSheetRoute extends RawDialogRoute<bool> {
  _ConfirmSheetRoute({
    required super.pageBuilder,
    super.barrierDismissible,
    super.barrierLabel,
    super.barrierColor,
    super.transitionDuration,
    super.transitionBuilder,
  });

  @override
  bool get semanticsDismissible => false;
}

/// Upper-cases with Turkish rules (i → İ, ı → I).
String _trUpper(String s) => s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

class _ConfirmSheet extends StatefulWidget {
  const _ConfirmSheet({
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.destructive,
    required this.confirmWord,
  });

  final String title, body, confirmLabel, cancelLabel;
  final bool destructive;
  final String? confirmWord;

  @override
  State<_ConfirmSheet> createState() => _ConfirmSheetState();
}

class _ConfirmSheetState extends State<_ConfirmSheet> {
  final _typed = TextEditingController();

  @override
  void initState() {
    super.initState();
    _typed.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  bool get _canConfirm {
    final word = widget.confirmWord;
    return word == null || _trUpper(_typed.text.trim()) == _trUpper(word);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final media = MediaQuery.of(context);
    final word = widget.confirmWord;

    final inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(BirikimRadius.input),
      borderSide: BorderSide(color: c.borderInput),
    );

    final cancel = BirikimButton.secondary(
      label: widget.cancelLabel,
      fontSize: _buttonFontSize,
      height: _buttonHeight,
      onPressed: () => Navigator.pop(context, false),
    );
    final confirm = BirikimButton(
      label: widget.confirmLabel,
      variant: widget.destructive ? BirikimButtonVariant.danger : BirikimButtonVariant.primary,
      fontSize: _buttonFontSize,
      height: _buttonHeight,
      onPressed: _canConfirm ? () => Navigator.pop(context, true) : null,
    );

    final sheet = Material(
      color: c.bg,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(BirikimRadius.sheet)),
      clipBehavior: Clip.antiAlias,
      // Scrolls when large text or the keyboard leave it too little room.
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: media.size.height - media.viewInsets.bottom - media.viewPadding.top,
        ),
        child: SingleChildScrollView(
          child: Padding(
            padding: _sheetPadding.add(EdgeInsets.only(bottom: media.viewPadding.bottom)),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: _sheetGap,
              children: [
                Center(
                  child: Container(
                    width: _handleSize.width,
                    height: _handleSize.height,
                    decoration: BoxDecoration(
                      color: c.sheetHandle,
                      borderRadius: BorderRadius.circular(_handleSize.height / 2),
                    ),
                  ),
                ),
                Text(widget.title, style: display(26, c.ink, height: 1.15)),
                Text(widget.body, style: ui(15, FontWeight.w400, c.inkMuted, height: 1.45)),
                if (word != null)
                  SizedBox(
                    height: BirikimSize.input,
                    child: TextField(
                      controller: _typed,
                      autocorrect: false,
                      enableSuggestions: false,
                      textCapitalization: TextCapitalization.characters,
                      cursorColor: c.ink,
                      style: ui(16, FontWeight.w600, c.ink),
                      expands: true,
                      maxLines: null,
                      textAlignVertical: TextAlignVertical.center,
                      decoration: InputDecoration(
                        hintText: word,
                        hintStyle: ui(16, FontWeight.w600, c.placeholder),
                        filled: true,
                        fillColor: c.surface,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                        border: inputBorder,
                        enabledBorder: inputBorder,
                        focusedBorder: inputBorder,
                      ),
                    ),
                  ),
                if (isLargeText(context))
                  // Stacked with large text, so neither label is cut.
                  Column(
                    spacing: BirikimSpace.gridGap,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [cancel, confirm],
                  )
                else
                  Row(
                    spacing: BirikimSpace.gridGap,
                    children: [
                      Expanded(child: cancel),
                      Expanded(child: confirm),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Align(alignment: Alignment.bottomCenter, child: sheet),
    );
  }
}
