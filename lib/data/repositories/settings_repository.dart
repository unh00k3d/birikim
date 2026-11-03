import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/display_unit.dart';

/// Device-local preferences (unit, theme, chart options).
class SettingsRepository {
  SettingsRepository(this._prefs);

  final SharedPreferences _prefs;

  static Future<SettingsRepository> create() async =>
      SettingsRepository(await SharedPreferences.getInstance());

  DisplayUnit get unit => DisplayUnit.fromCode(_prefs.getString('unit'));
  Future<void> setUnit(DisplayUnit u) => _prefs.setString('unit', u.code);

  ThemeMode get themeMode => ThemeMode.values.byName(_prefs.getString('themeMode') ?? 'system');
  Future<void> setThemeMode(ThemeMode m) => _prefs.setString('themeMode', m.name);

  /// One of `1A 3A 6A 1Y Tümü`.
  String get chartRange => _prefs.getString('chartRange') ?? '1Y';
  Future<void> setChartRange(String r) => _prefs.setString('chartRange', r);

  bool get chartReal => _prefs.getBool('chartReal') ?? false;
  Future<void> setChartReal(bool v) => _prefs.setBool('chartReal', v);
}
