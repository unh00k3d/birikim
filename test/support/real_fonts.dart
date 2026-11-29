// Loads the app's bundled fonts, so layout tests measure text the way the
// phone does instead of with the much wider default test font.
import 'dart:io';

import 'package:flutter/services.dart';

Future<void> _family(String name, List<String> files) async {
  final loader = FontLoader(name);
  for (final f in files) {
    loader.addFont(Future.value(ByteData.sublistView(File('assets/fonts/$f').readAsBytesSync())));
  }
  await loader.load();
}

/// Registers Hanken Grotesk and Newsreader from `assets/fonts`.
Future<void> loadRealFonts() async {
  await _family('HankenGrotesk', [
    'HankenGrotesk-Regular.ttf',
    'HankenGrotesk-Medium.ttf',
    'HankenGrotesk-SemiBold.ttf',
    'HankenGrotesk-Bold.ttf',
  ]);
  await _family('Newsreader', ['Newsreader-Regular.ttf']);
}
