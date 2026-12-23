import 'package:flutter_test/flutter_test.dart';
import 'package:life_rank/feature/closeday/close_day_logic.dart';

void main() {
  // Thursday 2026-11-26: the week runs Monday 23 .. Sunday 29 November.
  final thu = DateTime(2026, 11, 26);

  group('weekProgress', () {
    test(
      'marks closed, today, missed and future days of the Monday-to-Sunday week',
      () {
        final p = weekProgress({
          DateTime(2026, 11, 23),
          DateTime(2026, 11, 25),
        }, thu);
        expect(p.days.map((d) => d.day.day).toList(), [
          23,
          24,
          25,
          26,
          27,
          28,
          29,
        ]);
        expect(p.days.map((d) => d.mark).toList(), [
          DayMark.closed, // Mon
          DayMark.missed, // Tue
          DayMark.closed, // Wed
          DayMark.today, // Thu
          DayMark.future,
          DayMark.future,
          DayMark.future,
        ]);
        expect(p.closed, 2);
      },
    );

    test('today counts as closed once it is closed', () {
      final p = weekProgress({thu}, thu);
      expect(p.days[3].mark, DayMark.closed);
      expect(p.closed, 1);
    });

    test(
      'ignores days outside the current week and the time part of a date',
      () {
        final p = weekProgress({
          DateTime(2026, 11, 22, 23, 59),
          DateTime(2026, 11, 30),
          DateTime(2026, 11, 24, 18, 30),
        }, thu);
        expect(p.closed, 1);
        expect(p.days[1].mark, DayMark.closed);
      },
    );

    test('a Sunday still belongs to the week that started on Monday', () {
      final p = weekProgress({DateTime(2026, 11, 23)}, DateTime(2026, 11, 29));
      expect(p.days.first.day, DateTime(2026, 11, 23));
      expect(p.days.last.mark, DayMark.today);
      expect(p.closed, 1);
    });

    test('goal: 5 of 7 days; remaining never goes below zero', () {
      final five = {for (var d = 23; d <= 27; d++) DateTime(2026, 11, d)};
      final p = weekProgress(five, DateTime(2026, 11, 27));
      expect(p.goal, weeklyClosedGoal);
      expect(p.goalMet, isTrue);
      expect(p.remaining, 0);
      final six = weekProgress({
        ...five,
        DateTime(2026, 11, 28),
      }, DateTime(2026, 11, 28));
      expect(six.remaining, 0);
      expect(weekProgress({DateTime(2026, 11, 23)}, thu).remaining, 4);
    });
  });

  group('totals', () {
    test(
      'totalClosedDays counts each calendar day once and grows with more days',
      () {
        expect(totalClosedDays(const []), 0);
        expect(
          totalClosedDays({
            DateTime(2026, 11, 1),
            DateTime(2026, 11, 1, 9),
            DateTime(2026, 11, 2),
          }),
          2,
        );
        final before = totalClosedDays({DateTime(2026, 10, 1)});
        final after = totalClosedDays({
          DateTime(2026, 10, 1),
          DateTime(2026, 11, 20),
        });
        expect(after, greaterThan(before));
      },
    );

    test('isDayClosed compares calendar days', () {
      expect(
        isDayClosed({DateTime(2026, 11, 26)}, DateTime(2026, 11, 26, 20)),
        isTrue,
      );
      expect(
        isDayClosed({DateTime(2026, 11, 26)}, DateTime(2026, 11, 27)),
        isFalse,
      );
    });
  });

  test('CloseKind.parse round-trips names and rejects anything else', () {
    expect(CloseKind.parse('confirmed'), CloseKind.confirmed);
    expect(CloseKind.parse('empty'), CloseKind.empty);
    expect(CloseKind.parse('balance'), CloseKind.balance);
    expect(CloseKind.parse('bogus'), isNull);
    expect(CloseKind.parse(null), isNull);
  });
}
