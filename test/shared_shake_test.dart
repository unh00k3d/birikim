// Shake: the ±4 dp validation-error shake (handoff "Motion & haptics").
import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/ui/shared/shake.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Object signal) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: Shake(
        signal: signal,
        child: const SizedBox(width: 10, height: 10, key: Key('box')),
      ),
    ),
  ),
);

double _dx(WidgetTester tester) =>
    tester.getCenter(find.byKey(const Key('box'))).dx - tester.getCenter(find.byType(Center)).dx;

void main() {
  testWidgets('shakes when it appears, within 4 dp, and settles back', (tester) async {
    await tester.pumpWidget(_app(1));
    await tester.pump(); // the shake starts after the first frame
    final seen = <double>[];
    for (var i = 0; i < 12; i++) {
      await tester.pump(BirikimMotion.shake ~/ 12);
      seen.add(_dx(tester));
    }
    expect(seen.any((d) => d.abs() > 1), isTrue);
    expect(seen.every((d) => d.abs() <= 4), isTrue);
    await tester.pumpAndSettle();
    expect(_dx(tester), 0);
  });

  testWidgets('shakes again on a new signal only', (tester) async {
    await tester.pumpWidget(_app(1));
    await tester.pumpAndSettle();

    await tester.pumpWidget(_app(1));
    expect(tester.hasRunningAnimations, isFalse);

    await tester.pumpWidget(_app(2));
    await tester.pump(BirikimMotion.shake ~/ 4);
    expect(_dx(tester), isNot(0));
    await tester.pumpAndSettle();
  });

  testWidgets('stays still when animations are disabled', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(_app(1));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(_app(2));
    await tester.pump(BirikimMotion.shake ~/ 4);
    expect(_dx(tester), 0);
  });
}
