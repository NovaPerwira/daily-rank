import '../../core/util/format.dart';

/// How a day was closed (Hari Tertutup). A day closes only through an explicit action, never by opening the app.
enum CloseKind {
  /// At least one waiting item was confirmed.
  confirmed,

  /// The user said there was nothing to record.
  empty,

  /// The user checked a real balance against the books (Cek saldo 10 detik). Counts as closing only when nothing waits.
  balance;

  static CloseKind? parse(String? s) {
    for (final k in values) {
      if (k.name == s) return k;
    }
    return null;
  }
}

enum DayMark { closed, today, missed, future }

class WeekDay {
  final DateTime day;
  final DayMark mark;
  const WeekDay(this.day, this.mark);
}

/// Closed days of the current week (Monday to Sunday) against the weekly goal.
class WeekProgress {
  final List<WeekDay> days;
  final int closed;
  final int goal;
  const WeekProgress(this.days, this.closed, this.goal);

  bool get goalMet => closed >= goal;

  /// Days still needed this week; never negative.
  int get remaining => goal - closed < 0 ? 0 : goal - closed;
}

/// Weekly target: 5 of 7 days, so one or two missed days never end the week.
const int weeklyClosedGoal = 5;

DateTime weekStart(DateTime day) {
  final d = Dates.dateOnly(day);
  return Dates.addDays(d, -(d.weekday - 1));
}

WeekProgress weekProgress(
  Iterable<DateTime> closedDays,
  DateTime today, {
  int goal = weeklyClosedGoal,
}) {
  final t = Dates.dateOnly(today);
  final closed = {for (final d in closedDays) Dates.dateOnly(d)};
  final monday = weekStart(t);
  final days = <WeekDay>[];
  var count = 0;
  for (var i = 0; i < 7; i++) {
    final d = Dates.addDays(monday, i);
    final DayMark mark;
    if (closed.contains(d)) {
      mark = DayMark.closed;
      count++;
    } else if (Dates.sameDay(d, t)) {
      mark = DayMark.today;
    } else if (d.isBefore(t)) {
      mark = DayMark.missed;
    } else {
      mark = DayMark.future;
    }
    days.add(WeekDay(d, mark));
  }
  return WeekProgress(days, count, goal);
}

/// Every day ever closed. It only grows: a missed week never subtracts from it.
int totalClosedDays(Iterable<DateTime> closedDays) =>
    {for (final d in closedDays) Dates.dateOnly(d)}.length;

bool isDayClosed(Iterable<DateTime> closedDays, DateTime day) {
  final t = Dates.dateOnly(day);
  return closedDays.any((d) => Dates.sameDay(d, t));
}
