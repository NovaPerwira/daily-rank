import 'format.dart';

/// Calendar month (java.time.YearMonth equivalent). `toString()` gives "yyyy-MM".
class YearMonth implements Comparable<YearMonth> {
  final int year;
  final int month;

  const YearMonth(this.year, this.month);

  factory YearMonth.from(DateTime d) => YearMonth(d.year, d.month);

  factory YearMonth.now() => YearMonth.from(DateTime.now());

  static YearMonth? tryParse(String s) {
    final m = RegExp(r'^(\d{4})-(\d{2})$').firstMatch(s);
    if (m == null) return null;
    return YearMonth(int.parse(m.group(1)!), int.parse(m.group(2)!));
  }

  YearMonth plusMonths(int n) {
    final total = year * 12 + (month - 1) + n;
    return YearMonth(total ~/ 12, total % 12 + 1);
  }

  YearMonth minusMonths(int n) => plusMonths(-n);

  int get lengthOfMonth => Dates.daysInMonth(year, month);

  DateTime atDay(int day) => DateTime(year, month, day);

  DateTime get atEndOfMonth => DateTime(year, month, lengthOfMonth);

  bool isAfter(YearMonth o) => compareTo(o) > 0;
  bool isBefore(YearMonth o) => compareTo(o) < 0;

  @override
  int compareTo(YearMonth other) =>
      (year * 12 + month).compareTo(other.year * 12 + other.month);

  @override
  bool operator ==(Object other) =>
      other is YearMonth && other.year == year && other.month == month;

  @override
  int get hashCode => year * 12 + month;

  @override
  String toString() =>
      '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}';
}
