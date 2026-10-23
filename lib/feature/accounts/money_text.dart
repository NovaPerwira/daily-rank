import '../../core/api/money.dart';

/// "Rp 1.500.000" for whole amounts, "Rp 1.500.000,50" otherwise; negatives as "-Rp …". Exact: no floating point.
String formatMoney(Money m) {
  final abs = m.minor.abs();
  final whole = abs ~/ 100;
  final cents = abs % 100;
  final digits = whole.toString();
  final buf = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('.');
    buf.write(digits[i]);
  }
  final text = cents == 0
      ? buf.toString()
      : '$buf,${cents.toString().padLeft(2, '0')}';
  return '${m.isNegative ? '-' : ''}Rp $text';
}

/// Reads an amount typed the Indonesian way ("1.500.000", "1500000", "1.500.000,50", "Rp 25.000", "12,5").
/// Returns null when the text is ambiguous or invalid, so the form asks instead of guessing.
///
/// Rules: only digits, '.' and ',' (after removing "Rp" and spaces). The LAST separator is the decimal mark when it is
/// followed by one or two digits; a DOT followed by exactly three digits is a thousands mark (a comma followed by three
/// digits is rejected as ambiguous). Mixed use must be
/// consistent (dots as thousands and a comma as decimal, or the reverse).
Money? parseMoneyInput(String input) {
  var s = input
      .replaceAll(RegExp(r'[Rr][Pp]\.?'), '')
      .replaceAll(RegExp(r'\s'), '');
  if (s.isEmpty || !RegExp(r'^[0-9.,]+$').hasMatch(s)) return null;
  if (s.startsWith('.') ||
      s.startsWith(',') ||
      s.endsWith('.') ||
      s.endsWith(',')) {
    return null;
  }

  final lastDot = s.lastIndexOf('.');
  final lastComma = s.lastIndexOf(',');
  final last = lastDot > lastComma ? lastDot : lastComma;

  String whole = s;
  String frac = '';
  if (last >= 0) {
    final tail = s.substring(last + 1);
    final mark = s[last];
    final other = mark == '.' ? ',' : '.';
    final head = s.substring(0, last);
    if (mark == '.' &&
        tail.length == 3 &&
        !head.contains(other) &&
        _groupsOfThree(s, mark)) {
      whole = s.replaceAll(
        mark,
        '',
      ); // a dot followed by three digits is a thousands mark
    } else if (tail.isNotEmpty &&
        tail.length <= 2 &&
        !head.contains(mark) &&
        _groupsOfThree(head, other)) {
      whole = head.replaceAll(other, '');
      frac = tail;
    } else {
      return null;
    }
  }
  if (!RegExp(r'^\d+$').hasMatch(whole)) return null;
  if (whole.length > 1 && whole.startsWith('0')) return null;
  return Money.tryParse(frac.isEmpty ? whole : '$whole.$frac');
}

/// True when [s] is digits optionally grouped by [sep] as 1-3 digits then groups of exactly three.
bool _groupsOfThree(String s, String sep) {
  if (!s.contains(sep)) return RegExp(r'^\d+$').hasMatch(s);
  final parts = s.split(sep);
  if (parts.first.isEmpty ||
      parts.first.length > 3 ||
      !RegExp(r'^\d+$').hasMatch(parts.first)) {
    return false;
  }
  return parts
      .skip(1)
      .every((p) => p.length == 3 && RegExp(r'^\d{3}$').hasMatch(p));
}
