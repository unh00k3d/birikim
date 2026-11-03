/// The unit every money figure is expressed in (spec §8.5).
enum DisplayUnit {
  tryLira('TRY', '₺', '₺ Lira'),
  usd('USD', '\$', '\$ Dolar'),
  gramGold('XAU', 'gr', 'Gram altın');

  const DisplayUnit(this.code, this.symbol, this.label);

  /// Persisted value.
  final String code;
  final String symbol;

  /// Segmented-control label.
  final String label;

  static DisplayUnit fromCode(String? code) =>
      values.firstWhere((u) => u.code == code, orElse: () => tryLira);
}
