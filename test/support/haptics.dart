// Records the haptics a test triggers, e.g. 'HapticFeedbackType.heavyImpact'.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Starts recording haptic calls on the platform channel; the returned list
/// fills as they happen. Recording stops when the test ends.
List<String> recordHaptics(WidgetTester tester) {
  final haptics = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments as String);
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));
  return haptics;
}
