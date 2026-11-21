import 'package:birikim/ui/dashboard/empty_dashboard.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';

void main() {
  testWidgets('empty portfolio invites the first holding', (tester) async {
    await pumpDashboard(tester, holdings: const [], transactions: const []);
    expect(find.text('Tüm birikiminiz, tek bir toplamda.'), findsOneWidget);
    for (final step in [
      'Bir varlık türü seçin',
      'İlk alışınızı kaydedin',
      'Nominal ve reel getirinizi görün',
    ]) {
      expect(find.text(step), findsOneWidget);
    }
    expect(find.byType(AddHoldingFab), findsNothing);

    await scrollTo(tester, find.text('İlk varlığınızı ekleyin'));
    await tester.tap(find.text('İlk varlığınızı ekleyin'));
    await tester.pumpAndSettle();
    expect(find.text('route:/add:null'), findsOneWidget);
  });

  testWidgets('the add button opens the add-holding flow', (tester) async {
    await pumpDashboard(tester);
    expect(find.byType(EmptyDashboard), findsNothing);
    expect(find.byType(AddHoldingFab), findsOneWidget);
    await tester.tap(find.text('Varlık ekle'));
    await tester.pumpAndSettle();
    expect(find.text('route:/add:null'), findsOneWidget);
  });
}
