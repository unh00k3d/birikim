import 'package:flutter/painting.dart';

import '../../core/theme/birikim_theme.dart';

/// Asset classes, in the order the dashboard groups them.
enum AssetType {
  gold(
    'Altın ve madenler',
    'Altın',
    'Gram, çeyrek, yarım, tam, Cumhuriyet, bilezik, gümüş',
    AssetTypeColors.gold,
  ),
  fx('Döviz', 'Döviz', 'USD, EUR, GBP', AssetTypeColors.fx),
  fund('Yatırım fonu', 'Fon', 'TEFAS fonları, kod veya adla', AssetTypeColors.fund),
  stock('Hisse senedi', 'Hisse', 'Borsa İstanbul hisseleri', AssetTypeColors.stock),
  crypto('Kripto', 'Kripto', 'BTC, ETH, USDT, SOL ve diğerleri', AssetTypeColors.crypto),
  deposit('Vadeli mevduat', 'Mevduat', 'Banka, anapara, faiz ve vade ile', AssetTypeColors.deposit),
  cash('TL nakit', 'Nakit', 'Elinizdeki Türk lirası', AssetTypeColors.cash);

  const AssetType(this.label, this.shortLabel, this.description, this.color);

  /// Group header / S4 card title.
  final String label;

  /// Allocation row label.
  final String shortLabel;

  /// S4 card description.
  final String description;
  final Color color;
}
