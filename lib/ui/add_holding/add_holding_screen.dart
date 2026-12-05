import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:provider/provider.dart';

import '../../core/theme/birikim_theme.dart';
import '../../domain/models/asset_type.dart';
import '../shared/birikim_card.dart';
import '../shared/birikim_input.dart';
import '../shared/birikim_row.dart';
import '../shared/birikim_top_bar.dart';
import 'add_holding_view_model.dart';

/// S4 — Add holding (design handoff "S4"): step 1 picks the asset type,
/// step 2 the instrument. Back on step 2 returns to step 1.
class AddHoldingScreen extends StatelessWidget {
  const AddHoldingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AddHoldingViewModel>();
    final c = context.colors;
    final type = vm.type;

    return PopScope(
      canPop: vm.step == 1,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back(context, vm);
      },
      child: Scaffold(
        appBar: BirikimTopBar(
          title: 'Varlık ekle',
          caption: vm.stepCaption,
          captionSemanticsLabel: 'Adım ${vm.stepCaption}',
          onBack: type == null ? null : () => _back(context, vm),
        ),
        body: ListView(
          padding: _contentPad,
          children: [
            Semantics(
              header: true,
              container: true,
              child: Text(
                type == null ? 'Ne eklemek istersiniz?' : type.label,
                style: display(30, c.ink, height: 1.15),
              ),
            ),
            const SizedBox(height: _gap),
            if (type == null) const _TypeList() else const _InstrumentList(),
          ],
        ),
      ),
    );
  }
}

/// Step 2 → step 1, telling screen-reader users the step changed.
void _back(BuildContext context, AddHoldingViewModel vm) {
  vm.back();
  _announceStep(context, 'Adım ${vm.stepCaption}');
}

/// The list below the heading changes in place, so say so.
void _announceStep(BuildContext context, String message) =>
    SemanticsService.sendAnnouncement(View.of(context), message, Directionality.of(context));

/// Opens where the ViewModel says S4 continues, replacing S4 so saving
/// returns to wherever S4 was opened from.
void _go(BuildContext context, AddHoldingNext next) =>
    Navigator.pushReplacementNamed(context, next.route, arguments: next.arguments);

/// Step 1: one card per asset type.
class _TypeList extends StatelessWidget {
  const _TypeList();

  @override
  Widget build(BuildContext context) {
    final vm = context.read<AddHoldingViewModel>();
    return Column(
      spacing: BirikimSpace.gridGap,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final t in AssetType.values)
          _TypeCard(
            type: t,
            onTap: () {
              final next = vm.chooseType(t);
              if (next != null) {
                _go(context, next);
              } else {
                _announceStep(context, 'Adım ${vm.stepCaption}, ${t.label}');
              }
            },
          ),
      ],
    );
  }
}

/// Colour bar, type name and description, and "›" (handoff S4 step 1).
class _TypeCard extends StatelessWidget {
  const _TypeCard({required this.type, required this.onTap});

  final AssetType type;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Semantics(
      button: true,
      child: BirikimCard(
        padding: EdgeInsets.zero,
        radius: BirikimRadius.row,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            highlightColor: c.surfaceHighlight,
            splashFactory: NoSplash.splashFactory,
            child: Padding(
              padding: const EdgeInsets.all(BirikimSpace.cardPad),
              child: Row(
                spacing: _cardGap,
                children: [
                  Container(
                    width: _barWidth,
                    height: _barHeight,
                    decoration: BoxDecoration(
                      color: type.color,
                      borderRadius: BorderRadius.circular(_barRadius),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      spacing: _lineGap,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(type.label, style: ui(16, FontWeight.w600, c.ink)),
                        Text(
                          type.description,
                          style: ui(13, FontWeight.w400, c.inkMuted, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                  ExcludeSemantics(child: Text('›', style: ui(20, FontWeight.w400, c.inkFaint))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Step 2: the instruments of the chosen type with their current price,
/// a search field for crypto, funds and stocks, and the price caption.
class _InstrumentList extends StatelessWidget {
  const _InstrumentList();

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<AddHoldingViewModel>();
    final c = context.colors;
    final list = Column(
      spacing: _gap,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (vm.hasSearch)
          BirikimTextField(
            semanticLabel: vm.searchLabel,
            hint: vm.searchHint,
            onChanged: vm.setQuery,
            textInputAction: TextInputAction.search,
          ),
        // Fund list loading, ticker check running / not found / failed;
        // announced as it changes.
        if (vm.searchStatus case final status?)
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(status, style: ui(14, FontWeight.w500, c.inkMuted, height: 1.4)),
          ),
        if (vm.noResults)
          Padding(
            padding: const EdgeInsets.all(_emptyPad),
            // Announced as the list empties while typing.
            child: Semantics(
              liveRegion: true,
              child: Text(
                'Sonuç yok',
                style: ui(14, FontWeight.w500, c.inkFaint),
                textAlign: TextAlign.center,
              ),
            ),
          )
        else if (vm.rows.isNotEmpty)
          BirikimRowCard(
            children: [
              for (final o in vm.rows)
                BirikimListRow(
                  title: o.instrument.name,
                  subtitle: o.subtitle,
                  badge: o.held ? const _HeldChip() : null,
                  value: o.price,
                  tapHint: o.held ? 'Alış ekle' : null,
                  onTap: () => _go(context, vm.chooseInstrument(o.instrument)),
                ),
            ],
          ),
        // Its own stop, read after the list.
        Semantics(
          container: true,
          child: Text(vm.footnote, style: ui(12, FontWeight.w400, c.inkFaint, height: 1.4)),
        ),
      ],
    );
    return _SearchAnnouncer(message: vm.announcement, count: vm.announcements, child: list);
  }
}

/// Speaks what a finished search found: the status line just disappears
/// then, which a live region does not announce. Each new [count] speaks.
class _SearchAnnouncer extends StatefulWidget {
  const _SearchAnnouncer({required this.message, required this.count, required this.child});

  final String? message;
  final int count;
  final Widget child;

  @override
  State<_SearchAnnouncer> createState() => _SearchAnnouncerState();
}

class _SearchAnnouncerState extends State<_SearchAnnouncer> {
  @override
  void didUpdateWidget(_SearchAnnouncer old) {
    super.didUpdateWidget(old);
    if (old.count != widget.count && widget.message != null) {
      SemanticsService.sendAnnouncement(
        View.of(context),
        widget.message!,
        Directionality.of(context),
      );
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// "Portföyde": the user already holds this instrument.
class _HeldChip extends StatelessWidget {
  const _HeldChip();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Container(
      padding: _chipPad,
      decoration: BoxDecoration(
        color: c.goldTint,
        borderRadius: BorderRadius.circular(BirikimRadius.chip),
      ),
      child: Text('Portföyde', style: ui(11, FontWeight.w700, c.goldTintInk)),
    );
  }
}

// Layout values from the prototype that have no token of their own.
const _contentPad = EdgeInsets.fromLTRB(BirikimSpace.screenX, 4, BirikimSpace.screenX, 40);
const _gap = 16.0;
const _cardGap = 14.0;
const _barWidth = 12.0, _barHeight = 40.0, _barRadius = 4.0;
const _lineGap = 3.0;
const _emptyPad = 20.0;
const _chipPad = EdgeInsets.symmetric(horizontal: 8, vertical: 3);
