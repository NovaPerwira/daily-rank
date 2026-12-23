import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/core/theme/theme.dart';
import 'package:life_rank/feature/closeday/close_day_card.dart';
import 'package:life_rank/feature/closeday/close_day_logic.dart';
import 'package:life_rank/feature/dashboard/home_header.dart';

Widget _app(Widget child) => MaterialApp(
  theme: buildAppTheme(false),
  home: Scaffold(
    body: Padding(padding: const EdgeInsets.all(16), child: child),
  ),
);

Widget _header({
  int streakDays = 5,
  bool calm = false,
  VoidCallback? onStreak,
}) => _app(
  HomeHeader(
    name: 'Rahmat',
    rankLabel: 'Perunggu II',
    rankProgress: .4,
    avatar: const SizedBox(width: 40, height: 40),
    streakDays: streakDays,
    hidden: false,
    onToggleHidden: () {},
    onProfile: () {},
    onStreak: onStreak,
    calm: calm,
  ),
);

void main() {
  group('Beranda header streak button', () {
    testWidgets(
      'a running streak shows the flame with the day count and opens the page',
      (tester) async {
        var opened = 0;
        await tester.pumpWidget(_header(onStreak: () => opened++));
        expect(find.byKey(const ValueKey('home-streak')), findsOneWidget);
        expect(find.text('5'), findsOneWidget);
        expect(
          find.byIcon(Icons.local_fire_department_rounded),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('home-streak')));
        expect(opened, 1);
      },
    );

    testWidgets('calm mode shows a calendar, never the streak count', (
      tester,
    ) async {
      var opened = 0;
      await tester.pumpWidget(_header(calm: true, onStreak: () => opened++));
      expect(find.byKey(const ValueKey('home-streak')), findsNothing);
      expect(find.byKey(const ValueKey('home-calendar')), findsOneWidget);
      expect(find.text('5'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('home-calendar')));
      expect(opened, 1);
    });

    testWidgets('no streak yet shows the calendar', (tester) async {
      await tester.pumpWidget(_header(streakDays: 0, onStreak: () {}));
      expect(find.byKey(const ValueKey('home-calendar')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-streak')), findsNothing);
    });
  });

  group('BalanceCard', () {
    testWidgets(
      'shows the balance with the month income, expense and savings',
      (tester) async {
        await tester.pumpWidget(
          _app(
            const BalanceCard(
              amount: Text('Rp 1.000.000'),
              monthLabel: 'Bulan November',
              income: 'Rp 5 jt',
              expense: 'Rp 2 jt',
              savings: '60,0%',
            ),
          ),
        );
        for (final t in [
          'Saldo',
          'Rp 1.000.000',
          'Bulan November',
          'Pemasukan',
          'Rp 5 jt',
          'Pengeluaran',
          'Rp 2 jt',
          'Menabung',
          '60,0%',
        ]) {
          expect(find.text(t), findsOneWidget, reason: t);
        }
      },
    );

    testWidgets('without month numbers only the balance is shown', (
      tester,
    ) async {
      await tester.pumpWidget(_app(const BalanceCard(amount: Text('Rp 0'))));
      expect(find.text('Rp 0'), findsOneWidget);
      expect(find.text('Pemasukan'), findsNothing);
    });
  });

  group('compact Tutup Hari card', () {
    final week = weekProgress(const [], DateTime(2026, 11, 7));

    testWidgets('open day: one row with a Tutup button that starts closing', (
      tester,
    ) async {
      var closes = 0;
      await tester.pumpWidget(
        _app(
          CloseDayCardView(
            compact: true,
            waiting: 2,
            closed: false,
            week: week,
            onClose: () => closes++,
            rankLabel: 'Perunggu II',
          ),
        ),
      );
      expect(find.text('Tutup harimu'), findsOneWidget);
      expect(find.text('2 item menunggu · sekitar 10 detik'), findsOneWidget);
      // The compact card never carries the rank bar or the week.
      expect(find.byKey(const ValueKey('close-card-rank')), findsNothing);
      expect(find.text('Minggu ini'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('close-day-cta')));
      expect(closes, 1);
    });

    testWidgets('closed day: no button', (tester) async {
      await tester.pumpWidget(
        _app(
          CloseDayCardView(
            compact: true,
            waiting: 0,
            closed: true,
            week: week,
            onClose: () {},
          ),
        ),
      );
      expect(find.text('Hari ini sudah tertutup'), findsOneWidget);
      expect(find.byKey(const ValueKey('close-day-cta')), findsNothing);
    });
  });
}
