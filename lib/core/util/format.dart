import 'dart:math' as math;

import 'package:intl/intl.dart';

const String localeId = 'id_ID';

String _group(int value, String sep) {
  final negative = value < 0;
  final digits = value.abs().toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write(sep);
    buf.write(digits[i]);
  }
  return negative ? '-$buf' : buf.toString();
}

/// NumberFormat('#,###', 'id_ID'): 1500000 -> "1.500.000".
String idrGroup(num value) => value == 0 ? '0' : _group(value.round(), '.');

/// NumberFormat('#,###', 'en_US'): 1500000 -> "1,500,000".
String usdGroup(num value) => value == 0 ? '0' : _group(value.round(), ',');

/// "Rp 1.500.000" / "-Rp 1.500.000".
String rupiah(num value) {
  final text = idrGroup(value.abs());
  return value < 0 ? '-Rp $text' : 'Rp $text';
}

extension DoubleFormatX on num {
  /// Dart's toStringAsFixed.
  String fixed(int digits) => toDouble().toStringAsFixed(digits);
}

/// Compact "Rp 1.5M / 2Jt / 300Rb" style.
String formatIdrCompact(double idr) {
  if (idr < 0) return '-${formatIdrCompact(-idr)}';
  if (idr >= 1000000000) return 'Rp ${(idr / 1000000000).fixed(1)}M';
  if (idr >= 1000000) return 'Rp ${(idr / 1000000).fixed(0)}Jt';
  if (idr >= 1000) return 'Rp ${(idr / 1000).fixed(0)}Rb';
  return 'Rp ${idr.fixed(0)}';
}

/// Calendar-date helpers. A "LocalDate" is a DateTime at local midnight.
class Dates {
  Dates._();

  static DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime today() => dateOnly(DateTime.now());

  static DateTime now() => DateTime.now();

  /// "YYYY-MM-DD".
  static String iso(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String format(DateTime t, String pattern) =>
      DateFormat(pattern, 'en_US').format(t);

  static String id(DateTime t, String pattern) =>
      DateFormat(pattern, localeId).format(t);

  /// Parses "YYYY-MM-DD" or a full ISO timestamp, keeping the calendar date as written.
  static DateTime? parseDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final s = raw.trim();
    final head = s.length >= 10 ? s.substring(0, 10) : s;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(head);
    if (m == null) return null;
    return DateTime(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

  /// Parses an ISO-8601 timestamp (with or without offset) into local time.
  static DateTime? parseDateTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final s = raw.trim();
    final parsed = DateTime.tryParse(s);
    if (parsed != null) return parsed.toLocal();
    return parseDate(s);
  }

  static bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static DateTime addDays(DateTime d, int days) =>
      DateTime(d.year, d.month, d.day + days);

  static int daysBetween(DateTime from, DateTime to) => DateTime.utc(
    to.year,
    to.month,
    to.day,
  ).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

  static int daysInMonth(int year, int month) =>
      DateTime(year, month + 1, 0).day;

  /// Monday = 1 ... Sunday = 7, like java.time.DayOfWeek.
  static int weekday(DateTime d) => d.weekday;
}

double clampD(double v, double lo, double hi) => math.max(lo, math.min(hi, v));
int clampI(int v, int lo, int hi) => math.max(lo, math.min(hi, v));
