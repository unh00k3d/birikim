import 'dart:io';

import 'package:birikim/core/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the version in settings matches pubspec.yaml', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final match = RegExp(r'^version:\s*(\S+)$', multiLine: true).firstMatch(pubspec);
    expect(match, isNotNull);
    final version = match!.group(1)!;
    expect(version, '1.0.0+1');
    expect(version.split('+').first, AppConfig.version);
  });
}
