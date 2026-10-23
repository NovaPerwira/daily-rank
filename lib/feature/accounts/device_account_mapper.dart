import '../../core/api/accounts_api.dart';
import '../../core/api/ledger_models.dart';
import '../../core/api/money.dart';
import '../../core/model/pocket_category.dart';

/// A device pocket that cannot be uploaded as it is, with the reason shown to the user. It is left untouched on the device.
class PocketProblem {
  final String pocketId;
  final String name;
  final String reason;
  const PocketProblem(this.pocketId, this.name, this.reason);
}

class PocketMapping {
  final List<DeviceAccount> accounts;
  final List<PocketProblem> problems;
  const PocketMapping(this.accounts, this.problems);
}

/// Turns the on-device pockets ("kantong") into accounts for upload.
///
/// Rules (docs: database/schema.md §5, API contract §7.1):
/// - Unknown is not zero: a pocket whose opening balance is 0 is uploaded as "balance not entered yet"; the user
///   can confirm a real zero later. A non-zero opening balance is uploaded as known.
/// - Credit pockets store the amount owed as a positive number on the device; the server stores money owed as negative.
/// - Trading, crypto and other investment pockets are uploaded as plain `investment` accounts: the trading
///   module is optional and not enabled by default, and a trading-scope account cannot take part in transfers yet.
/// - An opening balance with more than two decimals is not rounded; that pocket is reported instead.
class DeviceAccountMapper {
  DeviceAccountMapper._();

  static LedgerAccountType typeOf(AccountType t) => switch (t) {
    AccountType.cash => LedgerAccountType.cash,
    AccountType.bank => LedgerAccountType.bank,
    AccountType.ewallet => LedgerAccountType.ewallet,
    AccountType.credit => LedgerAccountType.credit,
    AccountType.investment ||
    AccountType.trading ||
    AccountType.crypto => LedgerAccountType.investment,
    AccountType.other => LedgerAccountType.other,
  };

  static PocketMapping map(
    List<WalletPocket> pockets, {
    required DateTime today,
  }) {
    final accounts = <DeviceAccount>[];
    final problems = <PocketProblem>[];
    final seen = <String>{};
    for (final p in pockets) {
      final name = p.name.trim();
      if (p.id.isEmpty || p.id.length > 64) {
        problems.add(PocketProblem(p.id, name, 'Id kantong tidak valid'));
        continue;
      }
      if (!seen.add(p.id)) {
        problems.add(PocketProblem(p.id, name, 'Id kantong ganda'));
        continue;
      }
      if (name.isEmpty || name.length > 80) {
        problems.add(
          PocketProblem(p.id, name, 'Nama kosong atau terlalu panjang'),
        );
        continue;
      }
      final Money magnitude;
      try {
        magnitude = Money.fromJson(p.initialBalance.abs());
      } on FormatException {
        problems.add(
          PocketProblem(
            p.id,
            name,
            'Saldo awal tidak valid (lebih dari 2 desimal atau terlalu besar)',
          ),
        );
        continue;
      }
      final type = typeOf(p.type);
      final known = magnitude.minor != 0;
      // A credit pocket's number is the debt; storage wants money owed as zero or negative.
      final opening = type.isLiability ? -magnitude : magnitude;
      accounts.add(
        DeviceAccount(
          legacyId: p.id,
          name: name,
          type: type,
          openingBalance: opening,
          openingKnown: known,
          openingDate: _openingDate(p.createdAt, today),
        ),
      );
    }
    return PocketMapping(accounts, problems);
  }

  /// The pocket's creation day, unless that is before 1990 or in the future (then today).
  static DateTime _openingDate(DateTime created, DateTime today) {
    final d = DateTime(created.year, created.month, created.day);
    final t = DateTime(today.year, today.month, today.day);
    if (d.year < 1990 || d.isAfter(t)) return t;
    return d;
  }
}
