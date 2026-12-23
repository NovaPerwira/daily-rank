import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:life_rank/core/theme/theme.dart';
import 'package:life_rank/feature/closeday/close_day_card.dart';
import 'package:life_rank/feature/closeday/close_day_controller.dart';
import 'package:life_rank/feature/closeday/close_day_logic.dart';
import 'package:life_rank/feature/closeday/close_day_screen.dart';
import 'package:life_rank/feature/closeday/day_closed_screen.dart';
import 'package:life_rank/feature/closeday/week_strip.dart';
import 'package:life_rank/feature/importer/classifier.dart';
import 'package:life_rank/feature/importer/import_engine.dart';

ImportedTx row(
  String id, {
  String merchant = 'Kopi Kenangan',
  double? amount = 28000,
  String source = 'mutasi.csv',
}) => ImportedTx(
  id: id,
  line: 1,
  raw: 'raw $id',
  date: DateTime(2026, 11, 26),
  time: null,
  description: merchant,
  merchant: merchant,
  amount: amount,
  direction: -1,
  kind: TxKind.expense,
  category: 'Makanan',
  account: 'GoPay',
  currency: 'IDR',
  reference: null,
  sourceFile: source,
  batchId: 'b',
  confidence: .9,
  needsReview: false,
  reasons: const [],
);

class FakeWorld {
  List<ImportedTx> waiting;
  final Set<DateTime> closed = {};
  final marks = <CloseKind>[];
  int recorded = 0;
  FakeWorld(this.waiting);

  CloseDayController controller() => CloseDayController(
    CloseDayPorts(
      today: () => DateTime(2026, 11, 26),
      pending: () => List.of(waiting),
      refresh: () async {},
      commit: (rows) async {
        final ids = rows.map((r) => r.id).toSet();
        waiting = waiting.where((t) => !ids.contains(t.id)).toList();
        return rows.where((r) => r.importable).length;
      },
      closedDays: () => closed,
      markClosed: (d, k) {
        closed.add(DateTime(d.year, d.month, d.day));
        marks.add(k);
      },
      claimXp: (_) async => 10,
      streakDays: () async => closed.length,
      recordedToday: () async => recorded,
    ),
  );
}

Widget app(Widget child) =>
    MaterialApp(theme: buildAppTheme(false), home: child);

void main() {
  final thu = DateTime(2026, 11, 26);

  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  group('WeekStrip', () {
    testWidgets(
      'draws one dot per day with the right marks and a spoken summary',
      (tester) async {
        final handle = tester.ensureSemantics();
        final week = weekProgress({
          DateTime(2026, 11, 23),
          DateTime(2026, 11, 25),
        }, thu);
        await tester.pumpWidget(app(Scaffold(body: WeekStrip(week: week))));
        expect(find.byKey(const ValueKey('week-dot-closed')), findsNWidgets(2));
        expect(find.byKey(const ValueKey('week-dot-today')), findsOneWidget);
        expect(find.byKey(const ValueKey('week-dot-missed')), findsOneWidget);
        expect(find.byKey(const ValueKey('week-dot-future')), findsNWidgets(3));
        expect(
          find.bySemanticsLabel(
            'Minggu ini: 2 dari 7 hari tertutup, tujuan 5 hari',
          ),
          findsOneWidget,
        );
        handle.dispose();
      },
    );
  });

  group('CloseDayCardView', () {
    testWidgets(
      'open day: invites to close, shows waiting items, and the CTA calls back',
      (tester) async {
        var taps = 0;
        await tester.pumpWidget(
          app(
            Scaffold(
              body: CloseDayCardView(
                waiting: 4,
                closed: false,
                week: weekProgress(const {}, thu),
                onClose: () => taps++,
              ),
            ),
          ),
        );
        expect(find.text('Tutup harimu'), findsOneWidget);
        expect(find.text('4 item menunggu'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('close-day-cta')));
        expect(taps, 1);
      },
    );

    testWidgets('no items waiting is said plainly', (tester) async {
      await tester.pumpWidget(
        app(
          Scaffold(
            body: CloseDayCardView(
              waiting: 0,
              closed: false,
              week: weekProgress(const {}, thu),
              onClose: () {},
            ),
          ),
        ),
      );
      expect(find.text('Tidak ada item menunggu'), findsOneWidget);
    });

    testWidgets(
      'closed day: no CTA, and the total never-decreasing promise is shown',
      (tester) async {
        await tester.pumpWidget(
          app(
            Scaffold(
              body: CloseDayCardView(
                waiting: 0,
                closed: true,
                week: weekProgress({thu}, thu),
                onClose: () {},
              ),
            ),
          ),
        );
        expect(find.text('Hari ini sudah tertutup'), findsOneWidget);
        expect(find.byKey(const ValueKey('close-day-cta')), findsNothing);
        expect(find.textContaining('tidak pernah berkurang'), findsOneWidget);
      },
    );

    testWidgets('week goal reached is announced', (tester) async {
      final five = {for (var d = 23; d <= 27; d++) DateTime(2026, 11, d)};
      await tester.pumpWidget(
        app(
          Scaffold(
            body: CloseDayCardView(
              waiting: 0,
              closed: true,
              week: weekProgress(five, DateTime(2026, 11, 27)),
              onClose: () {},
            ),
          ),
        ),
      );
      expect(find.text('Tujuan minggu ini tercapai'), findsOneWidget);
    });
  });

  group('CloseDayScreen', () {
    testWidgets(
      'lists waiting rows; "Betul semua" confirms them and then offers to close',
      (tester) async {
        final w = FakeWorld([row('a'), row('b', merchant: 'Gojek')]);
        await tester.pumpWidget(
          app(CloseDayScreen(controller: w.controller())),
        );
        await tester.pumpAndSettle();
        expect(find.text('Kopi Kenangan'), findsOneWidget);
        expect(find.text('Gojek'), findsOneWidget);
        expect(find.text('Betul semua (2 tersisa)'), findsOneWidget);
        expect(
          find.text('Tidak ada transaksi hari ini'),
          findsNothing,
          reason: 'rows are waiting, so "nothing to record" is not offered',
        );

        await tester.tap(find.text('Betul semua (2 tersisa)'));
        await tester.pumpAndSettle();
        // Confirmed rows stay on screen with a check instead of vanishing.
        expect(find.byKey(const ValueKey('close-done-a')), findsOneWidget);
        expect(find.byKey(const ValueKey('close-item-a')), findsNothing);
        expect(find.text('2 dari 2 selesai'), findsOneWidget);
        expect(find.text('Selesai, tutup hari'), findsOneWidget);

        await tester.tap(find.text('Selesai, tutup hari'));
        await tester.pumpAndSettle();
        expect(w.marks, [CloseKind.confirmed]);
      },
    );

    testWidgets('one row can be confirmed on its own with Betul', (
      tester,
    ) async {
      final w = FakeWorld([row('a'), row('b', merchant: 'Gojek')]);
      await tester.pumpWidget(app(CloseDayScreen(controller: w.controller())));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('betul-a')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('close-done-a')), findsOneWidget);
      expect(find.byKey(const ValueKey('close-item-b')), findsOneWidget);
      expect(find.byKey(const ValueKey('close-item-a')), findsNothing);
      expect(find.text('1 dari 2 selesai'), findsOneWidget);
    });

    testWidgets(
      'a row that cannot be recorded yet says why and offers Lengkapi, not Betul',
      (tester) async {
        final w = FakeWorld([row('a', amount: null)]);
        await tester.pumpWidget(
          app(CloseDayScreen(controller: w.controller())),
        );
        await tester.pumpAndSettle();
        expect(find.text('Nominal belum jelas'), findsOneWidget);
        expect(find.text('Lengkapi'), findsOneWidget);
        expect(find.byKey(const ValueKey('betul-a')), findsNothing);
        expect(find.text('Betul semua (0 tersisa)'), findsNothing);
      },
    );

    testWidgets(
      'nothing waiting and nothing recorded: close as "nothing to record"',
      (tester) async {
        final w = FakeWorld([]);
        await tester.pumpWidget(
          app(CloseDayScreen(controller: w.controller())),
        );
        await tester.pumpAndSettle();
        expect(find.text('Tidak ada yang menunggu'), findsOneWidget);
        await tester.tap(find.text('Tidak ada transaksi hari ini'));
        await tester.pumpAndSettle();
        expect(w.marks, [CloseKind.empty]);
      },
    );

    testWidgets(
      'records made by hand today are acknowledged and let the day close as confirmed',
      (tester) async {
        final w = FakeWorld([])..recorded = 3;
        await tester.pumpWidget(
          app(CloseDayScreen(controller: w.controller())),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('3 transaksi sudah kamu catat hari ini'),
          findsOneWidget,
        );
        expect(find.text('Tidak ada transaksi hari ini'), findsNothing);
        await tester.tap(find.text('Selesai, tutup hari'));
        await tester.pumpAndSettle();
        expect(w.marks, [CloseKind.confirmed]);
      },
    );

    testWidgets(
      'an already closed day shows that and offers no way to close again',
      (tester) async {
        final w = FakeWorld([row('a')]);
        w.closed.add(thu);
        await tester.pumpWidget(
          app(CloseDayScreen(controller: w.controller())),
        );
        await tester.pumpAndSettle();
        expect(find.text('Hari ini sudah tertutup'), findsOneWidget);
        expect(find.textContaining('Betul semua'), findsNothing);
        expect(find.text('Selesai, tutup hari'), findsNothing);
      },
    );
  });

  group('DayClosedScreen', () {
    CloseResult result({
      int xp = 10,
      int streak = 5,
      CloseKind kind = CloseKind.confirmed,
      int total = 42,
    }) => CloseResult(
      day: thu,
      kind: kind,
      xpPaid: xp,
      streakDays: streak,
      totalClosed: total,
      confirmedCount: 3,
      week: weekProgress({
        DateTime(2026, 11, 23),
        DateTime(2026, 11, 24),
        thu,
      }, thu),
    );

    testWidgets('celebrates the total, the XP, the streak and the week', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(DayClosedScreen(result: result(), totalXp: () => 0)),
      );
      await tester.pumpAndSettle();
      expect(find.text('42 hari tertutup'), findsOneWidget);
      expect(find.text('+10 XP Kebiasaan'), findsOneWidget);
      expect(find.text('Streak 5 hari'), findsOneWidget);
      expect(find.text('3 dari 7 hari'), findsOneWidget);
      expect(find.textContaining('tidak pernah berkurang'), findsOneWidget);
    });

    testWidgets(
      'XP already claimed today is said honestly, not shown as a new reward',
      (tester) async {
        await tester.pumpWidget(
          app(DayClosedScreen(result: result(xp: 0), totalXp: () => 0)),
        );
        await tester.pumpAndSettle();
        expect(find.text('XP hari ini sudah kamu ambil'), findsOneWidget);
        expect(find.textContaining('+0 XP'), findsNothing);
      },
    );

    testWidgets('a day closed as "nothing to record" is described as such', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          DayClosedScreen(
            result: result(kind: CloseKind.empty),
            totalXp: () => 0,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('tanpa transaksi'), findsOneWidget);
    });

    testWidgets('no streak chip for a first day', (tester) async {
      await tester.pumpWidget(
        app(DayClosedScreen(result: result(streak: 1), totalXp: () => 0)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Streak'), findsNothing);
    });

    testWidgets('rank progress comes from the XP source', (tester) async {
      await tester.pumpWidget(
        app(DayClosedScreen(result: result(), totalXp: () => 0)),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('day-closed-rank')), findsOneWidget);
    });
  });
}
