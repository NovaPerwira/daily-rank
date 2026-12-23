import 'dart:convert';

import '../../core/model/models.dart';
import '../../core/services/prefs.dart';
import '../../core/util/format.dart';
import '../journey/journey.dart';

/// The total balance the user last read off their own apps, and what the books said happened that same day.
/// Transactions carry a date but no time, so [sameDayNet] is what was already recorded on [date] at that moment:
/// the next check counts only what was recorded after it.
class BalanceSnapshot {
  final DateTime date;
  final int amount;
  final int sameDayNet;
  const BalanceSnapshot(this.date, this.amount, this.sameDayNet);

  Map<String, Object> toJson() => {
    'date': Dates.iso(date),
    'amount': amount,
    'sameDayNet': sameDayNet,
  };

  static BalanceSnapshot? fromJson(Object? o) {
    if (o is! Map) return null;
    final d = DateTime.tryParse('${o['date']}');
    final a = o['amount'];
    final n = o['sameDayNet'];
    if (d == null || a is! int || n is! int) return null;
    return BalanceSnapshot(Dates.dateOnly(d), a, n);
  }
}

/// Result of comparing a balance read today with the books. Always an estimate: recorded income and spending only.
class BalanceReconciliation {
  final int previous;
  final int netSince;
  final int actual;
  const BalanceReconciliation({
    required this.previous,
    required this.netSince,
    required this.actual,
  });

  int get expected => previous + netSince;

  /// Positive: more money than the books explain. Negative: less (cash spent, fees not captured).
  int get unexplained => actual - expected;
  bool get matches => unexplained == 0;
}

/// Income minus spending recorded in whole rupiah, from [from] (inclusive) up to [to] (inclusive).
/// Transfers are not money coming in or going out; saving and investing move money between your own holdings and
/// are left out so a balance check never claims to know where they went.
int netRecorded(List<TransactionModel> txs, DateTime from, DateTime to) {
  final a = Dates.dateOnly(from);
  final b = Dates.dateOnly(to);
  var net = 0;
  for (final t in txs) {
    final d = Dates.dateOnly(t.date);
    if (d.isBefore(a) || d.isAfter(b) || t.isTransfer) continue;
    if (t.type == 'income') net += t.amount.round();
    if (t.type == 'expense') net -= t.amount.round();
  }
  return net;
}

/// First check: nothing to compare with yet, so the reading becomes the baseline (null). Later checks compare it.
BalanceReconciliation? reconcileBalance({
  required BalanceSnapshot? previous,
  required int actual,
  required List<TransactionModel> txs,
  required DateTime today,
}) {
  if (previous == null) return null;
  final since = netRecorded(txs, previous.date, today) - previous.sameDayNet;
  return BalanceReconciliation(
    previous: previous.amount,
    netSince: since,
    actual: actual,
  );
}

/// The last balance reading, kept on the device per account.
class BalanceSnapshotStore {
  BalanceSnapshotStore._();

  static String _key() => 'balance_snapshot_v1:${AccountScope.user ?? 'guest'}';

  static BalanceSnapshot? read() {
    try {
      final raw = Prefs.getString(_key());
      return raw == null ? null : BalanceSnapshot.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  static void write(BalanceSnapshot s) =>
      Prefs.setString(_key(), jsonEncode(s.toJson()));
}
