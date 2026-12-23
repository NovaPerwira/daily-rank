// ── Amounts ─────────────────────────────────────────────────────────────────

/// [direction]: -1 money out (debit), +1 money in (credit), 0 unknown.
class ParsedAmount {
  final double value;
  final int direction;
  const ParsedAmount(this.value, this.direction);

  ParsedAmount copyWith({int? direction}) =>
      ParsedAmount(value, direction ?? this.direction);
}

/// Locale-aware amount parsing. Handles `Rp 25.000`, `25,000`, `25.000,50`, `1,250.75`, `(50.000)`,
/// `DB 50.000`, `CR 100.000`, `-50.000`, `50.000-`. The decimal separator is never guessed from one
/// value alone when it is ambiguous (`25.000` / `25,000`): [decimalSeparator] comes from the whole file.
class AmountParser {
  AmountParser._();

  static final RegExp _debitMarkers = RegExp(
    r'(?<![A-Z])(DB|DR|D|DEBIT|DEBET)(?![A-Z])',
    caseSensitive: false,
  );
  static final RegExp _creditMarkers = RegExp(
    r'(?<![A-Z])(CR|K|KR|CREDIT|KREDIT)(?![A-Z])',
    caseSensitive: false,
  );
  static final RegExp _currency = RegExp(
    r'(RP\.?|IDR|USD|US\$|\$|€|EUR|SGD|MYR)',
    caseSensitive: false,
  );

  /// Number-looking token inside free text (used by line extraction).
  static final RegExp token = RegExp(
    r"(?<![\d/:])\(?[-+]?(?:Rp\.?\s?|IDR\s?)?\d{1,3}(?:[.,' ]\d{3})+(?:[.,]\d{1,2})?\)?-?(?![\d/:])|(?<![\d/:.,])\(?[-+]?(?:Rp\.?\s?|IDR\s?)?\d+(?:[.,]\d{1,2})?\)?-?(?![\d/:.,])",
  );

  static ParsedAmount? parse(String? raw, [String? decimalSeparator]) {
    if (raw == null || raw.trim().isEmpty) return null;
    var s = raw.trim();
    var direction = 0;
    if (_debitMarkers.hasMatch(s)) direction = -1;
    if (_creditMarkers.hasMatch(s)) direction = direction == -1 ? 0 : 1;
    s = s
        .replaceAll(_debitMarkers, ' ')
        .replaceAll(_creditMarkers, ' ')
        .replaceAll(_currency, ' ')
        .trim();
    if (s.startsWith('(') && s.endsWith(')')) {
      direction = -1;
      s = s.substring(1, s.length - 1).trim();
    }
    if (s.endsWith('-')) {
      direction = -1;
      s = s.substring(0, s.length - 1).trim();
    }
    if (s.startsWith('-')) {
      direction = -1;
      s = s.substring(1).trim();
    }
    if (s.startsWith('+')) {
      direction = 1;
      s = s.substring(1).trim();
    }
    s = s.replaceAll(' ', '').replaceAll("'", '');
    if (s.isEmpty ||
        !RegExp(r'^[0-9.,]+$').hasMatch(s) ||
        !RegExp(r'\d').hasMatch(s))
      return null;
    final normalized = _normalizeSeparators(s, decimalSeparator);
    if (normalized == null) return null;
    final value = double.tryParse(normalized);
    if (value == null) return null;
    return ParsedAmount(value, direction);
  }

  static int _count(String s, String ch) => ch.allMatches(s).length;

  static String? _normalizeSeparators(String s, String? hint) {
    final dots = _count(s, '.');
    final commas = _count(s, ',');
    if (dots > 0 && commas > 0) {
      final dec = s.lastIndexOf(',') > s.lastIndexOf('.') ? ',' : '.';
      final thousand = dec == ',' ? '.' : ',';
      if (_count(s, dec) > 1) return null;
      return s.replaceAll(thousand, '').replaceAll(dec, '.');
    }
    if (dots + commas == 0) return s;
    final sep = dots > 0 ? '.' : ',';
    final parts = s.split(sep);
    if (parts.length > 2) {
      return parts.skip(1).every((p) => p.length == 3) ? parts.join() : null;
    }
    if (parts[1].length != 3)
      return '${parts[0]}.${parts[1]}'; // 25.5 / 25,50 → decimal
    if (hint == sep)
      return '${parts[0]}.${parts[1]}'; // file says this separator is decimal
    return parts[0] +
        parts[1]; // 25.000 / 25,000 → thousands (IDR has no 3-digit decimals)
  }

  /// File-level decimal separator from sample values: a value with both separators decides it,
  /// otherwise a separator followed by exactly 1–2 digits at the end. Null = no evidence.
  static String? detectDecimalSeparator(List<String> samples) {
    String clean(String raw) => raw.replaceAll(RegExp(r'[^0-9.,]'), '');
    for (final raw in samples) {
      final s = clean(raw);
      if (s.contains('.') && s.contains(','))
        return s.lastIndexOf(',') > s.lastIndexOf('.') ? ',' : '.';
    }
    for (final raw in samples) {
      final s = clean(raw);
      final m = RegExp(r'[.,]\d{1,2}$').firstMatch(s);
      if (m != null) {
        final ch = m.group(0)![0];
        if (_count(s, ch) == 1) return ch;
      }
    }
    return null;
  }
}

// ── Dates ───────────────────────────────────────────────────────────────────

enum DateOrder { dmy, mdy, ymd }

class ClockTime {
  final int hour;
  final int minute;
  const ClockTime(this.hour, this.minute);

  @override
  String toString() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  static ClockTime? tryParse(String? s) {
    if (s == null) return null;
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(s);
    if (m == null) return null;
    return ClockTime(int.parse(m.group(1)!), int.parse(m.group(2)!));
  }
}

class ParsedDate {
  final DateTime date;
  final ClockTime? time;
  final bool yearAssumed;
  const ParsedDate(this.date, this.time, this.yearAssumed);
}

DateTime? _safeDate(int y, int m, int d) {
  if (m < 1 || m > 12 || d < 1) return null;
  final last = DateTime(y, m + 1, 0).day;
  if (d > last) return null;
  return DateTime(y, m, d);
}

/// Dates as written by banks, e-wallets and spreadsheets (Indonesian and English month names).
class DateParser {
  DateParser._();

  static const Map<String, int> _months = {
    'jan': 1,
    'januari': 1,
    'january': 1,
    'feb': 2,
    'februari': 2,
    'february': 2,
    'peb': 2, //
    'mar': 3, 'maret': 3, 'march': 3, 'apr': 4, 'april': 4, 'mei': 5, 'may': 5,
    'jun': 6,
    'juni': 6,
    'june': 6,
    'jul': 7,
    'juli': 7,
    'july': 7,
    'agu': 8,
    'agt': 8,
    'ags': 8,
    'agustus': 8, 'aug': 8, 'august': 8, 'sep': 9, 'sept': 9, 'september': 9,
    'okt': 10,
    'oktober': 10,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'nopember': 11,
    'november': 11,
    'des': 12, 'desember': 12, 'dec': 12, 'december': 12,
  };

  static final RegExp _iso = RegExp(
    r'(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2}))?(?:\.\d+)?(Z|[+-]\d{2}:?\d{2})?)?',
  );
  static final RegExp _numeric = RegExp(
    r'(?<!\d)(\d{1,4})[/.\-](\d{1,2})(?:[/.\-](\d{2,4}))?(?!\d)',
  );
  static final RegExp _named = RegExp(
    r'(?<![A-Za-z\d])(\d{1,2})[\s\-/.]*([A-Za-z]{3,9})\.?(?:[\s\-/.,]*(\d{2,4}))?(?![A-Za-z])',
  );
  static final RegExp _clock = RegExp(
    r'(?<!\d)([01]?\d|2[0-3])[:.]([0-5]\d)(?::([0-5]\d))?(?!\d)',
  );

  /// Raw numeric date tokens, used to decide the file's day/month order.
  static List<(int, int)> numericTokens(String text) {
    final out = <(int, int)>[];
    for (final m in _numeric.allMatches(text)) {
      final a = m.group(1)!;
      if (a.length == 4) continue;
      out.add((int.parse(a), int.parse(m.group(2)!)));
    }
    return out;
  }

  /// Order for the whole file + whether it was a guess (all values ≤ 12). Indonesian default: DMY.
  static (DateOrder, bool) detectOrder(List<(int, int)> tokens) {
    if (tokens.any((t) => t.$1 > 12 && t.$2 <= 12))
      return (DateOrder.dmy, false);
    if (tokens.any((t) => t.$2 > 12 && t.$1 <= 12))
      return (DateOrder.mdy, false);
    final varying =
        tokens.map((t) => t.$1).toSet().length > 1 &&
        tokens.map((t) => t.$2).toSet().length > 1;
    return (DateOrder.dmy, tokens.isNotEmpty && varying);
  }

  static int? findYear(String text) {
    final counts = <int, int>{};
    for (final m in RegExp(r'(?<!\d)(20\d{2})(?!\d)').allMatches(text)) {
      final y = int.parse(m.group(1)!);
      counts[y] = (counts[y] ?? 0) + 1;
    }
    int? best;
    var n = 0;
    counts.forEach((k, v) {
      if (v > n) {
        n = v;
        best = k;
      }
    });
    return best;
  }

  /// Parses a date (and time if present). Timestamps with a zone/offset are converted to local time so
  /// transactions land on the user's local calendar day.
  static ParsedDate? parse(
    String? raw, {
    DateOrder order = DateOrder.dmy,
    int? fallbackYear,
  }) {
    if (raw == null || raw.trim().isEmpty) return null;
    final s = raw.trim();
    final iso = _iso.firstMatch(s);
    if (iso != null) {
      final y = int.parse(iso.group(1)!);
      final mo = int.parse(iso.group(2)!);
      final d = int.parse(iso.group(3)!);
      final hh = iso.group(4);
      final off = iso.group(7);
      try {
        if (hh != null && off != null) {
          final utc = DateTime.parse(iso.group(0)!);
          final local = utc.toLocal();
          return ParsedDate(
            DateTime(local.year, local.month, local.day),
            ClockTime(local.hour, local.minute),
            false,
          );
        }
        final date = _safeDate(y, mo, d);
        if (date == null) return null;
        return ParsedDate(
          date,
          hh != null
              ? ClockTime(int.parse(hh), int.parse(iso.group(5)!))
              : null,
          false,
        );
      } catch (_) {
        return null;
      }
    }
    final timeSource = s.replaceAll(_numeric, ' ').replaceAll(_named, ' ');
    final cm = _clock.firstMatch(timeSource);
    final time = cm == null
        ? null
        : ClockTime(int.parse(cm.group(1)!), int.parse(cm.group(2)!));
    final named = _named.firstMatch(s);
    if (named != null) {
      final month = _months[named.group(2)!.toLowerCase()];
      if (month != null) {
        final (year, assumed) = _year(named.group(3), fallbackYear);
        final date = _safeDate(year, month, int.parse(named.group(1)!));
        return date == null ? null : ParsedDate(date, time, assumed);
      }
    }
    final numeric = _numeric.firstMatch(s);
    if (numeric != null) {
      final a = numeric.group(1)!;
      final b = int.parse(numeric.group(2)!);
      if (a.length == 4) {
        final date = _safeDate(
          int.parse(a),
          b,
          int.parse(numeric.group(3) ?? '0'),
        );
        return date == null ? null : ParsedDate(date, time, false);
      }
      final (year, assumed) = _year(numeric.group(3), fallbackYear);
      final day = order == DateOrder.mdy ? b : int.parse(a);
      final month = order == DateOrder.mdy ? int.parse(a) : b;
      final date = _safeDate(year, month, day);
      return date == null ? null : ParsedDate(date, time, assumed);
    }
    return null;
  }

  /// Excel serial date (days since 1899-12-30).
  static DateTime? fromExcelSerial(double v) {
    if (v < 20000 || v > 80000) return null;
    final base = DateTime(1899, 12, 30);
    return DateTime(base.year, base.month, base.day + v.toInt());
  }

  static (int, bool) _year(String? raw, int? fallback) {
    if (raw != null && raw.length == 4) return (int.parse(raw), false);
    if (raw != null && raw.length == 2) return (2000 + int.parse(raw), false);
    return (fallback ?? DateTime.now().year, true);
  }
}
