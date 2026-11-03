import 'package:flutter/material.dart';

import '../../data/repositories/settings_repository.dart';
import '../../domain/models/display_unit.dart';

/// Display unit, theme and chart options — persisted on the device.
class PreferencesViewModel extends ChangeNotifier {
  PreferencesViewModel(this._repo)
      : unit = _repo.unit,
        themeMode = _repo.themeMode,
        chartRange = _repo.chartRange,
        chartReal = _repo.chartReal;

  final SettingsRepository _repo;

  DisplayUnit unit;
  ThemeMode themeMode;
  String chartRange;
  bool chartReal;

  void setUnit(DisplayUnit u) {
    if (u == unit) return;
    unit = u;
    _repo.setUnit(u);
    notifyListeners();
  }

  void setThemeMode(ThemeMode m) {
    themeMode = m;
    _repo.setThemeMode(m);
    notifyListeners();
  }

  void setChartRange(String r) {
    chartRange = r;
    _repo.setChartRange(r);
    notifyListeners();
  }

  void setChartReal(bool v) {
    chartReal = v;
    _repo.setChartReal(v);
    notifyListeners();
  }
}
