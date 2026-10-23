import 'money.dart';

/// Strict readers shared by the models: a missing or mistyped field is a [FormatException], never a guess.
String _str(Map<String, Object?> j, String k) {
  final v = j[k];
  if (v is String && v.isNotEmpty) return v;
  throw FormatException('missing or invalid "$k"');
}

String? _strOrNull(Map<String, Object?> j, String k) {
  final v = j[k];
  if (v == null) return null;
  if (v is String) return v;
  throw FormatException('invalid "$k"');
}

bool _bool(Map<String, Object?> j, String k) {
  final v = j[k];
  if (v is bool) return v;
  throw FormatException('missing or invalid "$k"');
}

int _int(Map<String, Object?> j, String k) {
  final v = j[k];
  if (v is int) return v;
  throw FormatException('missing or invalid "$k"');
}

DateTime _date(Map<String, Object?> j, String k) {
  final s = _str(j, k);
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(s)) {
    throw FormatException('invalid date "$k"');
  }
  final d = DateTime.tryParse(s.substring(0, 10));
  if (d == null) throw FormatException('invalid date "$k"');
  return DateTime(d.year, d.month, d.day);
}

T _enum<T>(
  List<T> values,
  String Function(T) wire,
  Map<String, Object?> j,
  String k,
) {
  final s = _str(j, k);
  for (final v in values) {
    if (wire(v) == s) return v;
  }
  throw FormatException('unknown value for "$k"');
}

/// `kind` of a new-model transaction (legacy rows have no kind and are not [LedgerTransaction]s).
enum LedgerKind {
  income('income'),
  expense('expense'),
  transfer('transfer'),
  refund('refund'),
  reversal('reversal'),
  adjustment('adjustment');

  final String wire;
  const LedgerKind(this.wire);
}

enum LedgerAccountType {
  cash('cash'),
  bank('bank'),
  ewallet('ewallet'),
  savings('savings'),
  credit('credit'),
  loan('loan'),
  investment('investment'),
  trading('trading'),
  other('other');

  final String wire;
  const LedgerAccountType(this.wire);
  bool get isLiability => this == credit || this == loan;
}

enum AccountScope {
  personal('personal'),
  business('business'),
  trading('trading');

  final String wire;
  const AccountScope(this.wire);
}

enum LedgerStatus {
  posted('posted'),
  voided('voided');

  final String wire;
  const LedgerStatus(this.wire);
}

/// Money direction of a leg: the existing `type` column (`income` = inflow, `expense` = outflow).
enum FlowDirection {
  inflow('income'),
  outflow('expense');

  final String wire;
  const FlowDirection(this.wire);
}

enum IncomeSourceKind {
  salary('salary'),
  allowance('allowance'),
  freelance('freelance'),
  businessDistribution('business_distribution'),
  tradingProfit('trading_profit'),
  investmentIncome('investment_income'),
  other('other');

  final String wire;
  const IncomeSourceKind(this.wire);
}

class LedgerAccount {
  final String id;
  final String name;
  final LedgerAccountType type;
  final AccountScope scope;
  final String currency;
  final Money openingBalance;
  final DateTime openingDate;
  final bool isLiquid;
  final bool isInvestable;
  final bool archived;

  /// False when the user has not entered the starting balance yet. [openingBalance] is then 0 but is NOT a
  /// confirmed zero: show "Belum diisi", and treat any total that includes it as incomplete.
  final bool openingBalanceKnown;

  /// Balance today as computed by the server; present when read from the balances view, null otherwise.
  final Money? balance;

  /// Id of the device pocket this account was uploaded from, if any.
  final String? legacyPocketId;

  const LedgerAccount({
    required this.id,
    required this.name,
    required this.type,
    required this.scope,
    required this.currency,
    required this.openingBalance,
    required this.openingDate,
    required this.isLiquid,
    required this.isInvestable,
    required this.archived,
    this.openingBalanceKnown = true,
    this.balance,
    this.legacyPocketId,
  });

  bool get isLiability => type.isLiability;

  factory LedgerAccount.fromJson(Map<String, Object?> j) => LedgerAccount(
    id: _str(j, 'id'),
    name: _str(j, 'name'),
    type: _enum(LedgerAccountType.values, (e) => e.wire, j, 'type'),
    scope: _enum(AccountScope.values, (e) => e.wire, j, 'scope'),
    currency: _currency(_str(j, 'currency')),
    openingBalance: Money.fromJson(j['opening_balance']),
    openingDate: _date(j, 'opening_date'),
    isLiquid: _bool(j, 'is_liquid'),
    isInvestable: _bool(j, 'is_investable'),
    archived: j['archived_at'] != null,
    openingBalanceKnown: j.containsKey('opening_balance_known')
        ? _bool(j, 'opening_balance_known')
        : true,
    balance: j['balance'] == null ? null : Money.fromJson(j['balance']),
    legacyPocketId: _strOrNull(j, 'legacy_pocket_id'),
  );
}

String _currency(String s) {
  if (!RegExp(r'^[A-Z]{3}$').hasMatch(s)) {
    throw const FormatException('invalid currency');
  }
  return s;
}

class IncomeSource {
  final String id;
  final String name;
  final IncomeSourceKind kind;
  final bool continuesWithoutWork;
  final bool active;

  const IncomeSource({
    required this.id,
    required this.name,
    required this.kind,
    required this.continuesWithoutWork,
    required this.active,
  });

  factory IncomeSource.fromJson(Map<String, Object?> j) => IncomeSource(
    id: _str(j, 'id'),
    name: _str(j, 'name'),
    kind: _enum(IncomeSourceKind.values, (e) => e.wire, j, 'kind'),
    continuesWithoutWork: _bool(j, 'continues_without_work'),
    active: _bool(j, 'active'),
  );
}

/// A transaction written under the new model. Legacy rows (no `kind`) are rejected here on purpose: they keep
/// using the existing `TransactionModel` until they are promoted.
class LedgerTransaction {
  final String id;
  final String accountId;
  final LedgerKind kind;
  final FlowDirection direction;
  final Money amount;
  final String currency;
  final String? category;
  final String? note;
  final DateTime date;
  final LedgerStatus status;
  final int revision;
  final String? transferGroupId;
  final String? reversesId;
  final String? incomeSourceId;
  final String? importRecordId;

  const LedgerTransaction({
    required this.id,
    required this.accountId,
    required this.kind,
    required this.direction,
    required this.amount,
    required this.currency,
    required this.category,
    required this.note,
    required this.date,
    required this.status,
    required this.revision,
    required this.transferGroupId,
    required this.reversesId,
    required this.incomeSourceId,
    required this.importRecordId,
  });

  bool get isVoided => status == LedgerStatus.voided;

  /// Signed effect on its account's balance (data model §10); voided rows have none.
  Money get signedAmount => isVoided
      ? Money.zero
      : (direction == FlowDirection.inflow ? amount : -amount);

  factory LedgerTransaction.fromJson(Map<String, Object?> j) {
    if (j['kind'] == null || j['account_id'] == null) {
      throw const FormatException('not a new-model transaction');
    }
    final amount = Money.fromJson(j['amount']);
    if (!amount.isPositive) {
      throw const FormatException('amount must be positive');
    }
    final revision = _int(j, 'revision');
    if (revision < 1) throw const FormatException('invalid revision');
    return LedgerTransaction(
      id: _str(j, 'id'),
      accountId: _str(j, 'account_id'),
      kind: _enum(LedgerKind.values, (e) => e.wire, j, 'kind'),
      direction: _enum(FlowDirection.values, (e) => e.wire, j, 'type'),
      amount: amount,
      currency: _currency(_str(j, 'currency')),
      category: _strOrNull(j, 'category'),
      note: _strOrNull(j, 'note'),
      date: _date(j, 'date'),
      status: _enum(LedgerStatus.values, (e) => e.wire, j, 'status'),
      revision: revision,
      transferGroupId: _strOrNull(j, 'transfer_group_id'),
      reversesId: _strOrNull(j, 'reverses_id'),
      incomeSourceId: _strOrNull(j, 'income_source_id'),
      importRecordId: _strOrNull(j, 'import_record_id'),
    );
  }
}

class CreateTransactionResult {
  final String id;
  final int revision;
  const CreateTransactionResult(this.id, this.revision);

  factory CreateTransactionResult.fromJson(Map<String, Object?> j) =>
      CreateTransactionResult(_str(j, 'id'), _int(j, 'revision'));
}

class CreateTransferResult {
  final String transferGroupId;
  final String outId;
  final String inId;
  const CreateTransferResult(this.transferGroupId, this.outId, this.inId);

  factory CreateTransferResult.fromJson(Map<String, Object?> j) =>
      CreateTransferResult(
        _str(j, 'transfer_group_id'),
        _str(j, 'out_id'),
        _str(j, 'in_id'),
      );
}

class VoidResult {
  /// Ids voided by this call: both legs for a transfer, empty when it was already voided.
  final List<String> voided;
  const VoidResult(this.voided);

  factory VoidResult.fromJson(Map<String, Object?> j) {
    final v = j['voided'];
    if (v is! List || v.any((e) => e is! String)) {
      throw const FormatException('invalid "voided"');
    }
    return VoidResult(List.unmodifiable(v.cast<String>()));
  }
}
