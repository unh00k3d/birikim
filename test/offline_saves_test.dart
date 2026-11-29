import 'dart:async';

import 'package:birikim/core/theme/birikim_theme.dart';
import 'package:birikim/data/repositories/background_writes.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/holding.dart';
import 'package:birikim/ui/add_holding/deposit_form_screen.dart';
import 'package:birikim/ui/add_holding/deposit_form_view_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'support/dashboard_harness.dart';

/// Holds every addDeposit until [answer] completes.
class _SlowRepo extends InMemoryPortfolioRepository {
  final answer = Completer<String>();
  var calls = 0;

  @override
  Future<String> addDeposit(String uid, DepositHolding d) {
    calls++;
    return answer.future;
  }
}

/// Lets a test say that the server rejected an earlier write.
class _RejectingRepo extends InMemoryPortfolioRepository {
  _RejectingRepo() : super(holdings: sampleHoldings, transactions: sampleTransactions);

  final _errors = StreamController<Object>.broadcast();

  void reject() => _errors.add(StateError('permission-denied'));

  @override
  Stream<Object> get writeErrors => _errors.stream;
}

void main() {
  group('BackgroundWrites', () {
    test('returns at once while the write is still waiting for the server', () {
      final writes = BackgroundWrites();
      final reported = <Object>[];
      writes.errors.listen(reported.add);
      // Never completes, like a Firestore write made offline.
      writes.start('add', Completer<void>().future);
      expect(reported, isEmpty);
      writes.dispose();
    });

    test('reports a write the server rejects', () async {
      final writes = BackgroundWrites();
      final reported = <Object>[];
      writes.errors.listen(reported.add);
      final server = Completer<void>();
      writes.start('add', server.future);
      server.completeError(StateError('permission-denied'));
      await pumpEventQueue();
      expect(reported, [isA<StateError>()]);
      writes.dispose();
    });

    test('a write that goes through reports nothing', () async {
      final writes = BackgroundWrites();
      final reported = <Object>[];
      writes.errors.listen(reported.add);
      writes.start('add', Future.value());
      await pumpEventQueue();
      expect(reported, isEmpty);
      writes.dispose();
    });
  });

  testWidgets('a rejected write shows an error toast over any screen', (tester) async {
    final repo = _RejectingRepo();
    await pumpDashboard(tester, portfolio: repo);
    expect(find.text('Değişiklik kaydedilemedi ve geri alındı.'), findsNothing);
    repo.reject();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Değişiklik kaydedilemedi ve geri alındı.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });

  testWidgets('a second tap while a deposit saves adds nothing', (tester) async {
    final repo = _SlowRepo();
    final vm =
        DepositFormViewModel(uid: 'local', repository: repo, today: DateTime.utc(2026, 10, 21))
          ..setBank('Akbank')
          ..setPrincipal('150.000')
          ..setRate('42');
    tester.view
      ..physicalSize = const Size(800, 1200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: birikimTheme(Brightness.light),
        home: ChangeNotifierProvider.value(value: vm, child: const DepositFormScreen()),
        onGenerateRoute: (s) => MaterialPageRoute(settings: s, builder: (_) => const SizedBox()),
      ),
    );
    await tester.tap(find.text('Mevduatı kaydet'));
    await tester.pump();
    expect(vm.saving, isTrue);
    await tester.tap(find.text('Mevduatı kaydet'));
    await tester.pump();
    expect(repo.calls, 1);

    repo.answer.complete('d9');
    await tester.pump();
    expect(vm.saving, isFalse);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
  });
}
