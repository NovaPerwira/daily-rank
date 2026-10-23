import 'ledger_models.dart';
import 'ledger_requests.dart';
import 'money.dart';

String _dateString(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// A new account typed in by the user. [openingBalance] null means "not known yet": the account is created with an
/// explicit unknown flag, never with a confirmed zero.
class AccountDraft {
  final String name;
  final LedgerAccountType type;
  final Money? openingBalance;
  final DateTime? openingDate;
  final bool isLiquid;
  final bool isInvestable;

  const AccountDraft({
    required this.name,
    required this.type,
    this.openingBalance,
    this.openingDate,
    this.isLiquid = false,
    this.isInvestable = false,
  });

  /// Same rules the database applies (check constraints), so the form can explain before sending.
  /// Liabilities are stored as money owed, i.e. zero or negative.
  List<FieldError> validate() {
    final errors = <FieldError>[];
    final n = name.trim();
    if (n.isEmpty || n.length > 80) {
      errors.add(const FieldError('name', 'E_ACCOUNT_INVALID'));
    }
    if (type == LedgerAccountType.trading) {
      errors.add(const FieldError('type', 'E_ACCOUNT_INVALID'));
    } // optional module, not in this form
    final ob = openingBalance;
    if (ob != null && type.isLiability && ob.isPositive) {
      errors.add(const FieldError('opening_balance', 'E_AMOUNT_INVALID'));
    }
    return errors;
  }

  Map<String, Object?> toRow(String userId) => {
    'user_id': userId,
    'name': name.trim(),
    'type': type.wire,
    'scope': 'personal',
    'currency': 'IDR',
    'opening_balance': (openingBalance ?? Money.zero).toDecimalString(),
    'opening_balance_known': openingBalance != null,
    if (openingDate != null) 'opening_date': _dateString(openingDate!),
    'is_liquid': isLiquid,
    'is_investable': isInvestable,
  };
}

/// Fields of an existing account that can change. Type, scope and currency are not here: they are locked once an
/// account has transactions (`E_ACCOUNT_LOCKED`).
class AccountPatch {
  final String? name;

  /// Entering a balance makes it known. There is no way to turn a known balance back into "unknown".
  final Money? openingBalance;
  final DateTime? openingDate;
  final bool? isLiquid;
  final bool? isInvestable;

  const AccountPatch({
    this.name,
    this.openingBalance,
    this.openingDate,
    this.isLiquid,
    this.isInvestable,
  });

  bool get isEmpty =>
      name == null &&
      openingBalance == null &&
      openingDate == null &&
      isLiquid == null &&
      isInvestable == null;

  List<FieldError> validate({required bool isLiability}) {
    final errors = <FieldError>[];
    final n = name?.trim();
    if (n != null && (n.isEmpty || n.length > 80)) {
      errors.add(const FieldError('name', 'E_ACCOUNT_INVALID'));
    }
    final ob = openingBalance;
    if (ob != null && isLiability && ob.isPositive) {
      errors.add(const FieldError('opening_balance', 'E_AMOUNT_INVALID'));
    }
    return errors;
  }

  Map<String, Object?> toValues() => {
    if (name != null) 'name': name!.trim(),
    if (openingBalance != null)
      'opening_balance': openingBalance!.toDecimalString(),
    if (openingBalance != null) 'opening_balance_known': true,
    if (openingDate != null) 'opening_date': _dateString(openingDate!),
    if (isLiquid != null) 'is_liquid': isLiquid,
    if (isInvestable != null) 'is_investable': isInvestable,
  };
}

/// An account that so far lived only on the user's device, ready to be uploaded.
class DeviceAccount {
  final String legacyId;
  final String name;
  final LedgerAccountType type;
  final Money openingBalance;
  final bool openingKnown;
  final DateTime openingDate;

  const DeviceAccount({
    required this.legacyId,
    required this.name,
    required this.type,
    required this.openingBalance,
    required this.openingKnown,
    required this.openingDate,
  });

  Map<String, Object?> toJson() => {
    'legacy_id': legacyId,
    'name': name,
    'type': type.wire,
    'currency': 'IDR',
    'opening_balance': openingBalance.toDecimalString(),
    'opening_known': openingKnown,
    'opening_date': _dateString(openingDate),
  };
}

enum UploadOutcome { created, exists, rejected }

class UploadResult {
  final String legacyId;
  final String? accountId;
  final UploadOutcome outcome;

  /// Stable error code when [outcome] is rejected.
  final String? code;
  const UploadResult({
    required this.legacyId,
    required this.accountId,
    required this.outcome,
    this.code,
  });
}

/// Account operations (S-16). Every method returns its result or throws `ApiError`.
abstract class AccountsApi {
  /// Active accounts of the signed-in user with today's server-computed balance, by name.
  Future<List<LedgerAccount>> listAccounts();

  Future<LedgerAccount> createAccount(AccountDraft draft);

  Future<LedgerAccount> updateAccount(String id, AccountPatch patch);

  /// Hides the account from lists; its history is kept. Idempotent.
  Future<void> archiveAccount(String id);

  /// Idempotent: accounts already uploaded come back as [UploadOutcome.exists] with the same account id.
  Future<List<UploadResult>> uploadDeviceAccounts(List<DeviceAccount> items);
}
