import 'dart:math' as math;

import '../../core/model/models.dart';
import '../../core/util/format.dart';
import 'journey.dart';

/// How the available balance was obtained — shown so estimates are never presented as facts.
enum BalanceSource { accounts, ledgerOnly }

class Pulse {
  final double available;
  final BalanceSource source;
  final double spentToday;
  final double spentWeek;

  /// Recent days with no records and no "nothing to record" confirmation.
  final List<DateTime> unrecordedDays;
  final int inboxPending;
  final DateTime? lastRecord;

  const Pulse({
    required this.available,
    required this.source,
    required this.spentToday,
    required this.spentWeek,
    required this.unrecordedDays,
    required this.inboxPending,
    required this.lastRecord,
  });

  /// Records are likely incomplete: balances and insights may be off.
  bool get possiblyIncomplete =>
      inboxPending > 0 ||
      unrecordedDays.length >= 2 ||
      source == BalanceSource.ledgerOnly;

  int get daysAway => lastRecord == null
      ? 1 << 30
      : Dates.daysBetween(lastRecord!, Dates.today());
}

double _spent(List<TransactionModel> txs, DateTime from, DateTime to) {
  final inRange = txs
      .where(
        (t) => !t.date.isBefore(from) && !t.date.isAfter(to) && !t.isTransfer,
      )
      .toList();
  final expense = inRange
      .where((t) => t.type == 'expense')
      .fold(0.0, (a, t) => a + t.amount);
  final refunds = inRange
      .where((t) => t.isRefund)
      .fold(0.0, (a, t) => a + t.amount);
  return math.max(0.0, expense - refunds);
}

/// Financial Pulse from recorded data only. Available balance = sum of asset accounts (opening balance
/// + their recorded transactions); without any account opening balance it falls back to the ledger
/// difference and says so ([BalanceSource.ledgerOnly]).
Pulse pulse(
  List<TransactionModel> txs,
  List<WalletPocket> pockets,
  Set<DateTime> reviewedDays,
  int inboxPending,
  double Function(WalletPocket) pocketBalance, {
  DateTime? today,
  int window = 7,
}) {
  final t = today ?? Dates.today();
  final assets = pockets.where((p) => !p.type.liability).toList();
  final hasOpening = assets.any((p) => p.initialBalance != 0.0);
  final double available;
  final BalanceSource source;
  if (hasOpening) {
    available = assets.fold(0.0, (a, p) => a + pocketBalance(p));
    source = BalanceSource.accounts;
  } else {
    available = txs
        .where((x) => !x.isTransfer)
        .fold(
          0.0,
          (a, x) =>
              a +
              (x.type == 'income'
                  ? x.amount
                  : (x.type == 'expense' ? -x.amount : 0.0)),
        );
    source = BalanceSource.ledgerOnly;
  }
  final recorded = txs.map((e) => e.date).toSet();
  // Yesterday backwards: today is still in progress.
  final unrecorded = [
    for (var i = 1; i <= window; i++) Dates.addDays(t, -i),
  ].where((d) => !recorded.contains(d) && !reviewedDays.contains(d)).toList();
  DateTime? last;
  for (final x in txs) {
    if (last == null || x.date.isAfter(last)) last = x.date;
  }
  return Pulse(
    available: available,
    source: source,
    spentToday: _spent(txs, t, t),
    spentWeek: _spent(txs, Dates.addDays(t, -(t.weekday - 1)), t),
    unrecordedDays: unrecorded,
    inboxPending: inboxPending,
    lastRecord: last,
  );
}

/// When to offer Catch-up Mode: a real gap or a backlog — never as a penalty.
bool needsCatchUp(Pulse p) =>
    p.inboxPending >= 5 ||
    p.unrecordedDays.length >= 3 ||
    (p.lastRecord != null && p.daysAway >= 3);

/// Breaks a backlog into small steps of [step] items.
int catchUpSteps(int inboxPending, int unrecordedDays, {int step = 10}) =>
    (inboxPending > 0 ? (inboxPending + step - 1) ~/ step : 0) +
    (unrecordedDays > 0 ? 1 : 0);
