import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:life_rank/core/model/models.dart';
import 'package:life_rank/core/services/prefs.dart';
import 'package:life_rank/core/theme/theme.dart';
import 'package:life_rank/core/ui/overlays.dart';
import 'package:life_rank/feature/dashboard/home_header.dart';
import 'package:life_rank/feature/closeday/balance_check.dart';
import 'package:life_rank/feature/closeday/balance_check_screen.dart';
import 'package:life_rank/feature/closeday/calm_mode.dart';
import 'package:life_rank/feature/closeday/chest_screen.dart';
import 'package:life_rank/feature/closeday/close_day_controller.dart';
import 'package:life_rank/feature/closeday/close_day_logic.dart';
import 'package:life_rank/feature/closeday/daily_chest.dart';
import 'package:life_rank/feature/importer/classifier.dart';
import 'package:life_rank/feature/importer/import_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

TransactionModel tx(
  String type,
  double amount,
  DateTime date, {
  String? category,
}) => TransactionModel(
  id: '${type}_${date.day}_$amount',
  userId: 'u',
  type: type,
  amount: amount,
  category: category,
  date: date,
);

ImportedTx waiting(String id) => ImportedTx(
  id: id,
  line: 1,
  raw: 'raw $id',
  date: DateTime(2026, 11, 26),
  time: null,
  description: 'Kopi',
  merchant: 'Kopi',
  amount: 28000,
  direction: -1,
  kind: TxKind.expense,
  category: 'Makanan',
  account: 'GoPay',
  currency: 'IDR',
  reference: null,
  sourceFile: 'm.csv',
  batchId: 'b',
  confidence: .9,
  needsReview: false,
  reasons: const [],
);

CloseDayController controller({
  List<ImportedTx> items = const [],
  List<CloseKind>? marks,
}) {
  final closed = <DateTime>{};
  return CloseDayController(
    CloseDayPorts(
      today: () => DateTime(2026, 11, 26),
      pending: () => List.of(items),
      refresh: () async {},
      commit: (rows) async => rows.length,
      closedDays: () => closed,
      markClosed: (d, k) {
        closed.add(DateTime(d.year, d.month, d.day));
        marks?.add(k);
      },
      claimXp: (_) async => 10,
      streakDays: () async => closed.length,
      recordedToday: () async => 0,
      claimKindXp: (_, k) async => k == CloseKind.balance ? 5 : 0,
    ),
  );
}

Widget app(Widget home) => MaterialApp(theme: buildAppTheme(false), home: home);

void main() {
  final today = DateTime(2026, 11, 26);

  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  group('balance reconciliation', () {
    test('counts income and spending only, never transfers or saving', () {
      final txs = [
        tx('income', 1000000, DateTime(2026, 11, 22)),
        tx('expense', 503000, DateTime(2026, 11, 23)),
        tx('expense', 90000, DateTime(2026, 11, 23), category: 'Transfer'),
        tx('saving', 200000, DateTime(2026, 11, 24)),
        tx('expense', 7000, DateTime(2026, 11, 20)),
      ];
      expect(netRecorded(txs, DateTime(2026, 11, 21), today), 497000);
    });

    test('the first check has nothing to compare with', () {
      expect(
        reconcileBalance(
          previous: null,
          actual: 412000,
          txs: const [],
          today: today,
        ),
        isNull,
      );
    });

    test(
      'reports the gap as unexplained instead of inventing a transaction',
      () {
        final r = reconcileBalance(
          previous: BalanceSnapshot(DateTime(2026, 11, 21), 1000000, 0),
          actual: 412000,
          txs: [tx('expense', 503000, DateTime(2026, 11, 23))],
          today: today,
        )!;
        expect(r.expected, 497000);
        expect(r.unexplained, -85000);
        expect(r.matches, isFalse);
      },
    );

    test(
      'what was recorded on the day of the last check is not counted twice',
      () {
        final r = reconcileBalance(
          previous: BalanceSnapshot(DateTime(2026, 11, 25), 500000, -20000),
          actual: 480000,
          txs: [tx('expense', 20000, DateTime(2026, 11, 25))],
          today: today,
        )!;
        expect(r.netSince, 0);
        expect(r.unexplained, -20000);
      },
    );

    test('a matching balance is reported as matching', () {
      final r = reconcileBalance(
        previous: BalanceSnapshot(DateTime(2026, 11, 21), 1000000, 0),
        actual: 497000,
        txs: [tx('expense', 503000, DateTime(2026, 11, 23))],
        today: today,
      )!;
      expect(r.matches, isTrue);
    });
  });

  group('BalanceSnapshotStore', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      Prefs.useInstance(await SharedPreferences.getInstance());
      AccountScope.setUser('user-1');
    });
    tearDown(() => AccountScope.setUser(null));

    test('round-trips per account and ignores corrupted data', () async {
      expect(BalanceSnapshotStore.read(), isNull);
      BalanceSnapshotStore.write(BalanceSnapshot(today, 412000, -28000));
      final s = BalanceSnapshotStore.read()!;
      expect([s.date, s.amount, s.sameDayNet], [today, 412000, -28000]);
      AccountScope.setUser('user-2');
      expect(BalanceSnapshotStore.read(), isNull);
      AccountScope.setUser('user-1');
      await Prefs.setString('balance_snapshot_v1:user-1', 'not json');
      expect(BalanceSnapshotStore.read(), isNull);
    });
  });

  group('balance close in the controller', () {
    test(
      'closes the day and pays the balance XP on top of the day XP',
      () async {
        final marks = <CloseKind>[];
        final c = controller(marks: marks);
        await c.load();
        final r = await c.close(CloseKind.balance);
        expect(r, isNotNull);
        expect(r!.kind, CloseKind.balance);
        expect(r.xpPaid, 15);
        expect(marks, [CloseKind.balance]);
      },
    );

    test('never skips rows that still wait for review', () async {
      final c = controller(items: [waiting('a')]);
      await c.load();
      expect(await c.close(CloseKind.balance), isNull);
    });
  });

  group('Peti Harian', () {
    DailyChestPorts ports({
      bool closed = true,
      bool balance = true,
      bool inbox = true,
      required List<int> paid,
    }) {
      final done = <String>{};
      return DailyChestPorts(
        today: () => today,
        dayClosed: (_) => closed,
        balanceChecked: (_) => balance,
        inboxClear: () => inbox,
        chestClaimed: (d) => done.contains(dailyChestKey(d)),
        claim: (d, xp) async {
          if (!done.add(dailyChestKey(d))) return false;
          paid.add(xp);
          return true;
        },
      );
    }

    test(
      'opens only when all three missions are done, and only once',
      () async {
        final paid = <int>[];
        expect(await ports(balance: false, paid: paid).open(), 0);
        final p = ports(paid: paid);
        expect(p.read().canOpen, isTrue);
        expect(await p.open(), 50);
        expect(await p.open(), 0);
        expect(paid, [50]);
        expect(p.read().claimed, isTrue);
      },
    );

    testWidgets('shows the reward before opening and pays it on tap', (
      tester,
    ) async {
      final paid = <int>[];
      await tester.pumpWidget(app(ChestScreen(ports: ports(paid: paid))));
      expect(find.byKey(const ValueKey('chest-reward')), findsOneWidget);
      expect(find.text('+50 XP'), findsOneWidget);
      expect(find.text('3 dari 3'), findsOneWidget);
      await tester.tap(find.text('Ambil hadiah'));
      await tester.pumpAndSettle();
      expect(paid, [50]);
      expect(find.byKey(const ValueKey('chest-paid')), findsOneWidget);
      expect(find.text('Sudah diambil'), findsOneWidget);
    });

    testWidgets('stays closed with a reason while a mission is open', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(ChestScreen(ports: ports(inbox: false, paid: []))),
      );
      expect(find.text('2 dari 3'), findsOneWidget);
      expect(
        find.text('Selesaikan misi di atas untuk membuka peti.'),
        findsOneWidget,
      );
    });
  });

  group('BalanceCheckScreen', () {
    testWidgets('first check saves a baseline and closes the day', (
      tester,
    ) async {
      BalanceSnapshot? saved;
      final marks = <CloseKind>[];
      await tester.pumpWidget(
        app(
          BalanceCheckScreen(
            controller: controller(marks: marks),
            loadTransactions: () async => const [],
            readSnapshot: () => null,
            writeSnapshot: (s) => saved = s,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('balance-input')),
        '412000',
      );
      await tester.tap(find.text('Cocokkan'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('balance-baseline')), findsOneWidget);
      await tester.tap(find.text('Simpan dan tutup hari'));
      await tester.pumpAndSettle();
      expect(saved?.amount, 412000);
      expect(marks, [CloseKind.balance]);
    });

    testWidgets('a later check shows the gap labelled as an estimate', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          BalanceCheckScreen(
            controller: controller(),
            loadTransactions: () async => [
              tx('expense', 503000, DateTime(2026, 11, 23)),
            ],
            readSnapshot: () =>
                BalanceSnapshot(DateTime(2026, 11, 21), 1000000, 0),
            writeSnapshot: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('balance-input')),
        '412000',
      );
      await tester.tap(find.text('Cocokkan'));
      await tester.pumpAndSettle();
      expect(find.text('Perkiraan'), findsOneWidget);
      expect(find.text('Belum terjelaskan'), findsOneWidget);
      expect(find.text('-Rp 85.000'), findsOneWidget);
    });

    testWidgets('an unreadable amount asks again instead of guessing', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          BalanceCheckScreen(
            controller: controller(),
            loadTransactions: () async => const [],
            readSnapshot: () => null,
            writeSnapshot: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cocokkan'));
      await tester.pumpAndSettle();
      expect(
        find.text('Tulis jumlahnya dengan angka, misalnya 412.000.'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('balance-baseline')), findsNothing);
    });
  });

  group('CalmMode', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      Prefs.useInstance(await SharedPreferences.getInstance());
      AccountScope.setUser('user-1');
    });
    tearDown(() => AccountScope.setUser(null));

    testWidgets(
      'the Beranda header drops rank and streak, keeps the greeting',
      (tester) async {
        Widget header(bool calm) => app(
          Scaffold(
            body: HomeHeader(
              name: 'Rahmat',
              rankLabel: 'Perunggu II',
              rankProgress: .4,
              avatar: const SizedBox(width: 40, height: 40),
              streakDays: 5,
              hidden: false,
              onToggleHidden: () {},
              onProfile: () {},
              calm: calm,
            ),
          ),
        );
        await tester.pumpWidget(header(false));
        expect(find.byKey(const ValueKey('home-rank')), findsOneWidget);
        expect(find.byKey(const ValueKey('home-streak')), findsOneWidget);
        await tester.pumpWidget(header(true));
        expect(find.byKey(const ValueKey('home-rank')), findsNothing);
        expect(find.byKey(const ValueKey('home-streak')), findsNothing);
        expect(find.text('Halo, Rahmat'), findsOneWidget);
      },
    );

    test(
      'achievement and rank-up popups are skipped, so nothing game-like appears',
      () async {
        Overlays.dismiss();
        await CalmMode.set(true);
        Overlays.achievement('Langkah pertama', 'Mencatat', 50);
        Overlays.rankUp('Perak', '🥈', Colors.grey);
        expect(Overlays.current.value, isNull);
        await CalmMode.set(false);
        Overlays.achievement('Langkah pertama', 'Mencatat', 50);
        expect(Overlays.current.value, isA<AchievementOverlay>());
        Overlays.dismiss();
      },
    );

    test('is off by default, persists, notifies, and is per account', () async {
      var notified = 0;
      CalmMode.instance.addListener(() => notified++);
      expect(CalmMode.on, isFalse);
      await CalmMode.set(true);
      expect(CalmMode.on, isTrue);
      expect(notified, 1);
      AccountScope.setUser('user-2');
      expect(CalmMode.on, isFalse);
    });
  });
}
