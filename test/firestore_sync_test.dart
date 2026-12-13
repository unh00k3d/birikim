// Firestore sync (US-5.5): pending-sync marks from Firestore metadata, the
// toast once changes saved offline have synced, and the stage-5 defaults.
import 'dart:async';

import 'package:birikim/core/app_config.dart';
import 'package:birikim/data/repositories/firestore_inflation_repository.dart';
import 'package:birikim/data/repositories/firestore_portfolio_repository.dart';
import 'package:birikim/data/repositories/in_memory_portfolio_repository.dart';
import 'package:birikim/data/sample/sample_portfolio.dart';
import 'package:birikim/domain/models/portfolio_transaction.dart';
import 'package:birikim/domain/models/tufe_series.dart';
import 'package:birikim/ui/shared/portfolio_view_model.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/dashboard_harness.dart';
import 'support/transaction_form_harness.dart';

const _synced = 'Bağlantı geldi — bekleyen işlemler senkronize edildi.';

/// Transactions as Firestore reports them: the test sets which are still
/// waiting for the server.
class _MetadataRepo extends InMemoryPortfolioRepository {
  _MetadataRepo() : super(holdings: sampleHoldings, transactions: sampleTransactions);

  final _txs = StreamController<List<PortfolioTransaction>>.broadcast();
  List<PortfolioTransaction> _last = sampleTransactions;

  @override
  bool get syncsWithServer => true;

  @override
  Stream<List<PortfolioTransaction>> watchTransactions(String uid) async* {
    yield _last;
    yield* _txs.stream;
  }

  /// Emits the sample transactions plus one new one, pending or not.
  void emit({required bool pending}) {
    _last = [
      ...sampleTransactions,
      PortfolioTransaction(
        id: 'new',
        holdingId: 'h1',
        date: DateTime(2026, 10, 21),
        side: TxSide.buy,
        quantity: 1,
        price: 10480,
        pendingSync: pending,
      ),
    ];
    _txs.add(_last);
  }
}

void main() {
  group('pending-sync marks', () {
    test('come from the document metadata', () {
      final data = <String, dynamic>{
        ...PortfolioTransaction(
          id: 't1',
          holdingId: 'h1',
          date: DateTime(2026, 10, 21),
          side: TxSide.buy,
          quantity: 1,
          price: 10480,
        ).toMap(),
        'createdAt': Timestamp.fromDate(DateTime(2026, 10, 21, 14, 2)),
      };

      final pending = FirestorePortfolioRepository.transactionFromDoc(
        't1',
        data,
        hasPendingWrites: true,
      );
      expect(pending.pendingSync, isTrue);
      expect(pending.createdAt, DateTime(2026, 10, 21, 14, 2));
      expect(pending.quantity, 1);

      final synced = FirestorePortfolioRepository.transactionFromDoc(
        't1',
        data,
        hasPendingWrites: false,
      );
      expect(synced.pendingSync, isFalse);
    });

    test('an offline write has no server time yet', () {
      final tx = FirestorePortfolioRepository.transactionFromDoc('t1', {
        'holdingId': 'h1',
        'date': '2026-10-21',
        'side': 'sell',
        'quantity': 2,
        'price': 100,
        'createdAt': null,
      }, hasPendingWrites: true);
      expect(tx.createdAt, isNull);
      expect(tx.side, TxSide.sell);
    });
  });

  group('synced after reconnection', () {
    Future<(PortfolioViewModel, _MetadataRepo, FakeConnectivity, List<void>)> setUpVm({
      required bool offline,
    }) async {
      final repo = _MetadataRepo();
      final net = FakeConnectivity(offline: offline);
      final vm = PortfolioViewModel(
        uid: 'u1',
        portfolio: repo,
        prices: FakePriceRepository(samplePrices()),
        inflation: FakeInflationRepository(syntheticTufe()),
        connectivity: net,
      );
      addTearDown(vm.dispose);
      final events = <void>[];
      vm.pendingSynced.listen(events.add);
      await pumpEventQueue();
      return (vm, repo, net, events);
    }

    test('a change saved offline reports once when it reaches the server', () async {
      final (vm, repo, net, events) = await setUpVm(offline: true);

      repo.emit(pending: true);
      await pumpEventQueue();
      expect(vm.hasPendingSync, isTrue);

      net.change(offline: false);
      await pumpEventQueue();
      expect(events, isEmpty, reason: 'still waiting for the server');

      repo.emit(pending: false);
      await pumpEventQueue();
      expect(vm.hasPendingSync, isFalse);
      expect(events, hasLength(1));

      repo.emit(pending: false);
      await pumpEventQueue();
      expect(events, hasLength(1));
    });

    test('changes still pending when the app starts offline are reported', () async {
      final repo = _MetadataRepo()..emit(pending: true);
      final net = FakeConnectivity(offline: true);
      final vm = PortfolioViewModel(
        uid: 'u1',
        portfolio: repo,
        prices: FakePriceRepository(samplePrices()),
        inflation: FakeInflationRepository(syntheticTufe()),
        connectivity: net,
      );
      addTearDown(vm.dispose);
      final events = <void>[];
      vm.pendingSynced.listen(events.add);
      await pumpEventQueue();
      expect(vm.hasPendingSync, isTrue);

      net.change(offline: false);
      repo.emit(pending: false);
      await pumpEventQueue();
      expect(events, hasLength(1));
    });

    test('an online save is pending only for a moment and is not reported', () async {
      final (_, repo, _, events) = await setUpVm(offline: false);

      repo.emit(pending: true);
      await pumpEventQueue();
      repo.emit(pending: false);
      await pumpEventQueue();
      expect(events, isEmpty);
    });

    test('a write still pending when the connection drops is reported', () async {
      final (_, repo, net, events) = await setUpVm(offline: false);

      repo.emit(pending: true);
      await pumpEventQueue();
      net.change(offline: true);
      await pumpEventQueue();
      net.change(offline: false);
      await pumpEventQueue();
      repo.emit(pending: false);
      await pumpEventQueue();
      expect(events, hasLength(1));
    });

    testWidgets('the dashboard shows the design toast', (tester) async {
      final repo = _MetadataRepo();
      final net = FakeConnectivity(offline: true);
      await pumpDashboard(tester, portfolio: repo, connectivity: net);

      repo.emit(pending: true);
      await tester.pump();
      net.change(offline: false);
      await tester.pump();
      expect(find.text(_synced), findsNothing);

      repo.emit(pending: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text(_synced), findsOneWidget);
      await waitForToast(tester);
    });
  });

  group('stage-5 defaults', () {
    test('Firebase is the default backend where it is configured', () {
      expect(AppConfig.defaultBackend(TargetPlatform.android), Backend.firebase);
      expect(AppConfig.defaultBackend(TargetPlatform.android, web: true), Backend.sqlite);
      for (final p in [TargetPlatform.iOS, TargetPlatform.linux, TargetPlatform.macOS]) {
        expect(AppConfig.defaultBackend(p), Backend.sqlite, reason: '$p has no Firebase config');
      }
    });
  });

  group('TÜFE from Firestore', () {
    final bundled = TufeSeries({'2026-08': 3000, '2026-09': 3050});

    test('without the shared document the bundled series stays', () {
      expect(FirestoreInflationRepository.merge(bundled, null).months, bundled.months);
      expect(FirestoreInflationRepository.merge(bundled, {'x': 1}).months, bundled.months);
    });

    test('newer months from the shared document are added', () {
      final merged = FirestoreInflationRepository.merge(bundled, {
        'months': {'2026-09': 3051, '2026-10': 3100},
      });
      expect(merged.months, {'2026-08': 3000, '2026-09': 3051, '2026-10': 3100});
      expect(merged.latestMonth, '2026-10');
    });

    test('malformed entries are skipped', () {
      final merged = FirestoreInflationRepository.merge(bundled, {
        'months': {'2026-10': 'x', '2026-11': -1, 'Kasım': 3200, '2026-12': 3300},
      });
      expect(merged.months.keys, ['2026-08', '2026-09', '2026-12']);
    });
  });
}
