import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:life_rank/core/theme/theme.dart';
import 'package:life_rank/feature/dashboard/month_summary.dart';

Widget host(Widget child) => MaterialApp(
  theme: buildAppTheme(false),
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
  });

  group('monthSavingsRate / formatSavingsRate', () {
    test('is (income - expense) / income', () {
      expect(monthSavingsRate(6500000, 3280000), closeTo(0.4954, 1e-4));
      expect(formatSavingsRate(monthSavingsRate(6500000, 3280000)), '49,5%');
    });

    test(
      'is unknown (null) when income is 0, never 0 or infinity (data model §12)',
      () {
        expect(monthSavingsRate(0, 0), isNull);
        expect(monthSavingsRate(0, 250000), isNull);
        expect(formatSavingsRate(null), 'Belum cukup data');
      },
    );

    test(
      'is negative when spending exceeds income, and 100% when nothing was spent',
      () {
        expect(formatSavingsRate(monthSavingsRate(1000000, 1250000)), '-25,0%');
        expect(formatSavingsRate(monthSavingsRate(1000000, 0)), '100,0%');
      },
    );
  });

  group('formatIdrShort', () {
    test('keeps one decimal instead of rounding to a whole million', () {
      expect(formatIdrShort(6500000), 'Rp 6,5 jt');
      expect(formatIdrShort(3280000), 'Rp 3,3 jt');
      expect(formatIdrShort(6000000), 'Rp 6 jt');
      expect(formatIdrShort(1250000000), 'Rp 1,3 M');
    });

    test('thousands, small amounts, zero and negatives', () {
      expect(formatIdrShort(120000), 'Rp 120 rb');
      expect(formatIdrShort(950), 'Rp 950');
      expect(formatIdrShort(0), 'Rp 0');
      expect(formatIdrShort(-1500000), '-Rp 1,5 jt');
    });

    test('does not print "1000 rb" at the million boundary', () {
      expect(formatIdrShort(999600), 'Rp 1 jt');
      expect(formatIdrShort(999400), 'Rp 999 rb');
    });
  });

  group('MonthSummaryRow', () {
    testWidgets(
      'names the month in Indonesian, labels the figures Tercatat and shows the three numbers',
      (tester) async {
        await tester.pumpWidget(
          host(
            MonthSummaryRow(
              month: DateTime(2026, 11, 28),
              income: 6500000,
              expense: 3280000,
            ),
          ),
        );
        expect(find.text('Ringkasan November'), findsOneWidget);
        expect(find.text('Tercatat'), findsOneWidget);
        expect(find.text('Pemasukan'), findsOneWidget);
        expect(find.text('Pengeluaran'), findsOneWidget);
        expect(find.text('Menabung'), findsOneWidget);
        expect(find.text('49,5%'), findsOneWidget);
        expect(find.text('Rp 6,5 jt'), findsOneWidget);
        expect(find.text('Rp 3,3 jt'), findsOneWidget);
      },
    );

    testWidgets(
      'says "Belum cukup data" instead of a rate when there is no income',
      (tester) async {
        await tester.pumpWidget(
          host(
            MonthSummaryRow(
              month: DateTime(2026, 11),
              income: 0,
              expense: 120000,
            ),
          ),
        );
        expect(find.text('Belum cukup data'), findsOneWidget);
        expect(find.text('0,0%'), findsNothing);
      },
    );

    testWidgets('hiding amounts masks every nominal but keeps the labels', (
      tester,
    ) async {
      await tester.pumpWidget(
        host(
          MonthSummaryRow(
            month: DateTime(2026, 11),
            income: 6500000,
            expense: 3280000,
            hidden: true,
          ),
        ),
      );
      expect(find.text('Rp •••'), findsNWidgets(2));
      expect(find.text('•••'), findsOneWidget);
      expect(find.textContaining('jt'), findsNothing);
      expect(find.textContaining('49'), findsNothing);
      expect(find.text('Pemasukan'), findsOneWidget);
    });
  });
}
