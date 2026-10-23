/// An exact amount of money in 1/100 units of one currency. Never a floating point value.
///
/// Wire format (requests): a decimal string such as "1234.50" (no exponent, at most 2 decimals).
/// Responses may carry a JSON number or string; both are read exactly or rejected (see [Money.fromJson]).
class Money implements Comparable<Money> {
  /// 9,999,999,999,999.99: the same ceiling the database enforces.
  static const int maxMinor = 999999999999999;

  final int minor;
  const Money._(this.minor);

  factory Money.ofMinor(int minor) {
    if (minor.abs() > maxMinor) throw RangeError('amount out of range');
    return Money._(minor);
  }

  static const Money zero = Money._(0);

  static final RegExp _unsigned = RegExp(r'^(\d{1,13})(?:\.(\d{1,2}))?$');
  static final RegExp _signed = RegExp(r'^(-)?(\d{1,13})(?:\.(\d{1,2}))?$');

  /// Strict: digits with an optional 1-2 digit fraction. Anything else (exponent, spaces, a third decimal) is null.
  static Money? tryParse(String input, {bool allowNegative = false}) {
    final m = (allowNegative ? _signed : _unsigned).firstMatch(input);
    if (m == null) return null;
    final negative = allowNegative && m.group(1) == '-';
    final whole = m.group(allowNegative ? 2 : 1)!;
    final frac = (m.group(allowNegative ? 3 : 2) ?? '').padRight(2, '0');
    final minor = int.parse(whole) * 100 + int.parse(frac);
    return Money._(negative ? -minor : minor);
  }

  static Money parse(String input, {bool allowNegative = false}) {
    final m = tryParse(input, allowNegative: allowNegative);
    if (m == null) throw const FormatException('not a valid amount');
    return m;
  }

  /// Reads a JSON value from the API. A number is accepted only if it is exactly representable in 1/100 units.
  static Money fromJson(Object? value) {
    if (value is String) return parse(value, allowNegative: true);
    if (value is int) return Money.ofMinor(value * 100);
    if (value is double) {
      if (!value.isFinite) throw const FormatException('amount is not finite');
      final scaled = value * 100;
      final rounded = scaled.roundToDouble();
      if ((scaled - rounded).abs() > 1e-6 || rounded.abs() > maxMinor) {
        throw const FormatException(
          'amount has more than 2 decimals or is out of range',
        );
      }
      return Money._(rounded.toInt());
    }
    throw const FormatException('amount must be a number or a string');
  }

  bool get isPositive => minor > 0;
  bool get isNegative => minor < 0;

  Money operator +(Money o) => Money.ofMinor(minor + o.minor);
  Money operator -(Money o) => Money.ofMinor(minor - o.minor);
  Money operator -() => Money._(-minor);

  /// "1234.50", "-0.05". Always two decimals; this is also the request wire format.
  String toDecimalString() {
    final abs = minor.abs();
    final s = '${abs ~/ 100}.${(abs % 100).toString().padLeft(2, '0')}';
    return minor < 0 ? '-$s' : s;
  }

  @override
  int compareTo(Money other) => minor.compareTo(other.minor);

  @override
  bool operator ==(Object other) => other is Money && other.minor == minor;

  @override
  int get hashCode => minor.hashCode;

  @override
  String toString() => 'Money(${toDecimalString()})';
}
