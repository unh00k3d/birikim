import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every labelled semantics node, in the order a screen reader visits
/// them: a node's own label first, then its children in traversal order
/// (as Android's accessibility bridge exposes them).
List<String> readingOrder(WidgetTester tester) {
  final out = <String>[];
  void walk(SemanticsNode n) {
    if (n.label.isNotEmpty) out.add(n.label);
    n.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder).forEach(walk);
  }

  walk(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
  return out;
}

/// Expects the node whose label starts with [first] to be read before the
/// one whose label starts with [then].
void expectReadBefore(WidgetTester tester, Pattern first, Pattern then) {
  final order = readingOrder(tester);
  final i = order.indexWhere((l) => l.startsWith(first));
  final j = order.indexWhere((l) => l.startsWith(then));
  final all = order.join(' | ');
  expect(i, isNot(-1), reason: 'no node starts with $first in: $all');
  expect(j, isNot(-1), reason: 'no node starts with $then in: $all');
  expect(i, lessThan(j), reason: all);
}
