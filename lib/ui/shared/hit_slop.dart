import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lets [child] take taps in a transparent band around it, without changing
/// its layout or how it is drawn: the band is [margin], widened further
/// until the area is at least [minSize] (e.g. 48 × 48 dp for Android). A
/// tap in the band reaches whatever is drawn at the nearest point of the
/// child.
///
/// Flutter only hit-tests inside a parent's bounds, so the band must lie
/// in space the parent owns, such as the gap between a Column's children,
/// or inside an ancestor [HitSlop] that reaches out as far. A ListView item
/// is wrapped in its own boundary, so the band must stay inside the item.
class HitSlop extends SingleChildRenderObjectWidget {
  const HitSlop({
    super.key,
    this.margin = EdgeInsets.zero,
    this.minSize = Size.zero,
    required Widget super.child,
  });

  final EdgeInsets margin;
  final Size minSize;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderHitSlop(margin, minSize);

  @override
  void updateRenderObject(BuildContext context, RenderHitSlop renderObject) => renderObject
    ..margin = margin
    ..minSize = minSize;
}

/// The render object of [HitSlop].
class RenderHitSlop extends RenderProxyBox {
  RenderHitSlop(this.margin, this.minSize);

  EdgeInsets margin;
  Size minSize;

  Rect get _area {
    final r = margin.inflateRect(Offset.zero & size);
    final dx = math.max(0.0, (minSize.width - r.width) / 2);
    final dy = math.max(0.0, (minSize.height - r.height) / 2);
    return Rect.fromLTRB(r.left - dx, r.top - dy, r.right + dx, r.bottom + dy);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!_area.contains(position)) return false;
    // A box contains its top and left edges but not its bottom and right.
    final inside = Offset(
      position.dx.clamp(0.0, math.max(0.0, size.width - _edge)),
      position.dy.clamp(0.0, math.max(0.0, size.height - _edge)),
    );
    return hitTestChildren(result, position: inside);
  }
}

const _edge = 0.01;
