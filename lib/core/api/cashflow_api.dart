import 'api_error.dart';
import 'money.dart';
import 'postgrest_gateway.dart';

/// The month summary computed by the server (RPC `monthly_cashflow`, formula `fv1`, financial-data-model.md §12).
///
/// Why it exists: showing "this month" used to need every transaction ever recorded on the device. The server sums
/// the month in one indexed query, so the cost no longer grows with the user's history.
class MonthlyCashflow {
  final String formulaVersion;
  final DateTime month;
  final Money income;
  final Money expense;
  final Money netSaving;

  /// `(income - expense) / income`; null = unknown because income is 0 (never shown as 0 or infinity).
  final double? savingsRate;
  final int ledgerRows;

  /// Rows recorded the old way (no `kind`). They are not guessed at, so while this is above 0 the figures are partial.
  final int legacyRows;
  final bool complete;

  const MonthlyCashflow({
    required this.formulaVersion,
    required this.month,
    required this.income,
    required this.expense,
    required this.netSaving,
    required this.savingsRate,
    required this.ledgerRows,
    required this.legacyRows,
    required this.complete,
  });

  factory MonthlyCashflow.fromJson(Map<String, Object?> json) {
    int count(Object? v) {
      if (v is int && v >= 0) return v;
      throw const FormatException('count must be a non-negative integer');
    }

    final rate = json['savings_rate'];
    if (rate != null && (rate is! num || !rate.isFinite)) {
      throw const FormatException('savings_rate must be a number or null');
    }
    final month = DateTime.tryParse('${json['month']}');
    final version = json['formula_version'];
    final complete = json['complete'];
    if (month == null || version is! String || complete is! bool) {
      throw const FormatException('malformed cashflow');
    }
    return MonthlyCashflow(
      formulaVersion: version,
      month: DateTime(month.year, month.month),
      income: Money.fromJson(json['income']),
      expense: Money.fromJson(json['expense']),
      netSaving: Money.fromJson(json['net_saving']),
      savingsRate: (rate as num?)?.toDouble(),
      ledgerRows: count(json['ledger_rows']),
      legacyRows: count(json['legacy_rows']),
      complete: complete,
    );
  }
}

abstract class CashflowApi {
  /// Income, expense and savings rate of the calendar month containing [month], personal lens.
  Future<MonthlyCashflow> monthlyCashflow(DateTime month);
}

/// [CashflowApi] over the RPC `monthly_cashflow` (security invoker: it only ever sees the caller's own rows).
class SupabaseCashflowApi implements CashflowApi {
  final PostgrestGateway _db;
  const SupabaseCashflowApi(this._db);

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-01';

  @override
  Future<MonthlyCashflow> monthlyCashflow(DateTime month) async {
    final res = await _db.rpc('monthly_cashflow', {'p_month': _date(month)});
    if (res is! Map) {
      throw const ApiError(ApiErrorCode.unknown, 'malformed cashflow');
    }
    try {
      return MonthlyCashflow.fromJson(Map<String, Object?>.from(res));
    } on FormatException {
      // The server sent something outside the contract: report it, never guess.
      throw const ApiError(ApiErrorCode.unknown, 'malformed cashflow');
    }
  }
}
