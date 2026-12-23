import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/demo/demo.dart';
import '../../core/services/local_stores.dart';
import '../../core/services/prefs.dart';
import '../../core/services/supa.dart';
import '../../core/util/format.dart';
import '../../core/util/json.dart';
import '../../core/util/year_month.dart';
import 'journey.dart';

/// One pending write. [match] is the equality filter for deletes.
class JourneyOp {
  final String table;

  /// "upsert" | "delete"
  final String kind;
  final Map<String, dynamic> row;
  final String? onConflict;
  final bool ignoreDuplicates;
  final Map<String, String> match;

  const JourneyOp(
    this.table,
    this.kind, {
    this.row = const {},
    this.onConflict,
    this.ignoreDuplicates = false,
    this.match = const {},
  });

  Map<String, dynamic> toJson() => {
    'table': table,
    'kind': kind,
    'row': row,
    'onConflict': onConflict,
    'ignoreDuplicates': ignoreDuplicates,
    'match': match,
  };

  factory JourneyOp.fromJson(Json o) => JourneyOp(
    o.str('table')!,
    o.str('kind')!,
    row: o.obj('row') ?? const {},
    onConflict: o.str('onConflict'),
    ignoreDuplicates: o.str('ignoreDuplicates') == 'true',
    match: {
      for (final e in (o.obj('match') ?? const <String, dynamic>{}).entries)
        e.key: e.value.toString(),
    },
  );
}

enum SyncStatus { idle, syncing, synced, offline, notSetUp }

/// Supabase sync for the journey data (tables from supabase/migrations/20261008000000_financial_journey.sql).
///
/// Offline-first: [JourneyStore] keeps the local copy; every change is pushed as an [JourneyOp]. Ops that
/// fail (offline, migration not applied yet) wait in a persisted outbox and are retried before the next
/// pull. The server wins on pull, except that a fresh server receives the device's existing data once.
class JourneySync {
  JourneySync._();

  static final ValueNotifier<SyncStatus> status = ValueNotifier(
    SyncStatus.idle,
  );

  static bool _flushing = false;
  static Completer<void>? _flushWait;

  static String _outboxKey() =>
      'journey_outbox_v1:${AccountScope.user ?? 'guest'}';

  static List<JourneyOp> _loadOutbox() {
    try {
      final raw = Prefs.getString(_outboxKey()) ?? '[]';
      return jsonObjects(jsonDecode(raw)).map(JourneyOp.fromJson).toList();
    } catch (_) {
      return [];
    }
  }

  static void _saveOutbox(List<JourneyOp> ops) {
    Prefs.setString(
      _outboxKey(),
      jsonEncode(ops.map((o) => o.toJson()).toList()),
    );
  }

  static String? get _user => AccountScope.user;

  /// Queues [op] and tries to send it right away.
  static void push(JourneyOp op) {
    if (_user == null) return;
    _saveOutbox([..._loadOutbox(), op]);
    unawaited(flush());
  }

  static Future<void> _execute(JourneyOp op) async {
    var row = op.row;
    // Older database without a newly added column (migration not applied yet): drop that
    // column and retry instead of blocking the whole queue.
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        final table = Supa.client.from(op.table);
        if (op.kind == 'upsert') {
          await table.upsert(
            row,
            onConflict: op.onConflict,
            ignoreDuplicates: op.ignoreDuplicates,
          );
        } else if (op.kind == 'delete') {
          await table.delete().match(op.match);
        }
        return;
      } catch (e) {
        final missing = RegExp(
          r"Could not find the '([a-z_]+)' column",
        ).firstMatch(e.toString())?.group(1);
        if (missing == null || !row.containsKey(missing)) rethrow;
        debugPrint(
          'JourneySync: column ${op.table}.$missing not on server yet; sending without it',
        );
        row = {...row}..remove(missing);
      }
    }
  }

  static bool _isMissingTable(Object e) {
    final m = e.toString();
    return m.contains('PGRST205') ||
        m.contains('does not exist') ||
        m.contains('42P01');
  }

  /// Sends queued ops in order; stops at the first failure so ordering is preserved.
  static Future<bool> flush() async {
    if (_flushing) {
      await _flushWait?.future;
      return _loadOutbox().isEmpty;
    }
    _flushing = true;
    _flushWait = Completer<void>();
    try {
      var ops = _loadOutbox();
      while (ops.isNotEmpty) {
        try {
          await _execute(ops.first);
        } catch (e) {
          final msg = e.toString();
          if (msg.contains('23505') || msg.contains('duplicate key')) {
            // Already on the server (e.g. reward claimed on another device): drop it.
          } else if ([
            '23514',
            '22P02',
            '22003',
            '23502',
            '23503',
            'check constraint',
          ].any(msg.contains)) {
            // Invalid data would block the queue forever; drop it and keep syncing the rest.
            debugPrint(
              'JourneySync: dropping rejected ${ops.first.table} op: $msg',
            );
          } else {
            status.value = _isMissingTable(e)
                ? SyncStatus.notSetUp
                : SyncStatus.offline;
            debugPrint('JourneySync: flush stopped: $msg');
            return false;
          }
        }
        ops = ops.sublist(1);
        _saveOutbox(ops);
      }
      return true;
    } finally {
      _flushing = false;
      _flushWait?.complete();
      _flushWait = null;
    }
  }

  /// Records a reward on the server first so the same key can't pay XP on two devices.
  /// Returns false when the server already has it; true when inserted or when offline (queued).
  static Future<bool> claimOnServer(String key, int xp) async {
    final uid = _user;
    if (uid == null) return true;
    final row = {'user_id': uid, 'reward_key': key, 'xp': xp};
    try {
      await Supa.client.from('xp_transactions').insert(row);
      return true;
    } catch (e) {
      final m = e.toString();
      if (m.contains('23505') || m.contains('duplicate key')) return false;
      push(
        JourneyOp(
          'xp_transactions',
          'upsert',
          row: row,
          onConflict: 'user_id,reward_key',
          ignoreDuplicates: true,
        ),
      );
      return true;
    }
  }

  // ── Pull ────────────────────────────────────────────────────────────────

  static Future<List<Json>?> _rows(String table) async {
    try {
      final r = await Supa.client.from(table).select();
      return jsonObjects(r);
    } catch (e) {
      if (_isMissingTable(e)) status.value = SyncStatus.notSetUp;
      debugPrint('JourneySync: pull $table failed: $e');
      return null;
    }
  }

  static String? _syncedFor;

  /// Pulls once per account per app run; later changes are pushed as they happen.
  static Future<void> syncOncePerSession() async {
    final u = _user;
    if (u == null) return;
    if (_syncedFor == u) return;
    _syncedFor = u;
    try {
      await sync();
    } catch (e) {
      debugPrint('JourneySync: sync failed: $e');
    }
  }

  /// Flushes pending writes, then replaces local journey data with the server copy.
  static Future<void> sync() async {
    final uid = _user;
    if (uid == null) return;
    status.value = SyncStatus.syncing;
    if (!await flush()) return;
    await PendingXp.flush(uid);
    JourneyStore.ensureLoaded();
    final local = JourneyStore.current;

    final profile = await _rows('financial_freedom_profiles');
    final goals = await _rows('financial_goals');
    final contributions = await _rows('goal_contributions');
    final budgets = await _rows('budgets');
    final health = await _rows('financial_health_scores');
    final xp = await _rows('xp_transactions');
    final checkIns = await _rows('financial_check_ins');
    final debts = await _rows('debts');
    final payments = await _rows('debt_payments');
    final investments = await _rows('investments');
    final recurring = await _rows('recurring_transactions');
    final netWorth = await _rows('net_worth_snapshots');
    if ([
      profile,
      goals,
      contributions,
      budgets,
      health,
      xp,
      checkIns,
      debts,
      payments,
      investments,
      recurring,
      netWorth,
    ].any((e) => e == null))
      return;

    final serverEmpty =
        [
          profile!,
          goals!,
          budgets!,
          debts!,
          investments!,
          recurring!,
        ].every((e) => e.isEmpty) &&
        xp!.isEmpty;
    if (serverEmpty && !local.isEmpty) {
      // First sync of this account: upload what the device already has, then keep it.
      _uploadAll(uid, local);
      await flush();
      status.value = SyncStatus.synced;
      return;
    }

    // Deposits minus withdrawals = money allocated to each goal.
    double signed(Json r) =>
        (r.dbl('amount') ?? 0.0) * (r.str('kind') == 'withdraw' ? -1 : 1);
    final byGoal = <String?, List<Json>>{};
    for (final c in contributions!) {
      byGoal.putIfAbsent(c.str('goal_id'), () => []).add(c);
    }
    final saved = {
      for (final e in byGoal.entries)
        e.key: e.value.fold(0.0, (a, r) => a + signed(r)),
    };
    final paysByDebt = <String?, List<Json>>{};
    for (final p in payments!) {
      paysByDebt.putIfAbsent(p.str('debt_id'), () => []).add(p);
    }
    final latestByCat = <String, Json>{};
    for (final b in budgets) {
      final cat = b.str('category') ?? '';
      final cur = latestByCat[cat];
      if (cur == null ||
          (b.str('period') ?? '').compareTo(cur.str('period') ?? '') >= 0)
        latestByCat[cat] = b;
    }
    final latestBudgets = [
      for (final e in latestByCat.entries)
        Budget(e.key, e.value.dbl('amount') ?? 0.0),
    ];
    final p = profile.isEmpty ? null : profile.first;
    final next = local.copyWith(
      profile: p == null
          ? local.profile
          : FreedomProfile(
              monthlyIncome: p.dbl('monthly_income') ?? 0.0,
              incomeType: p.str('income_type') ?? 'salary',
              payday: (p.dbl('payday') ?? 25.0).toInt(),
              balance: p.dbl('balance') ?? 0.0,
              savings: p.dbl('savings') ?? 0.0,
              investments: p.dbl('investments') ?? 0.0,
              debt: p.dbl('debt') ?? 0.0,
              essentialExpense: p.dbl('essential_expense') ?? 0.0,
              passiveIncome: p.dbl('passive_income') ?? 0.0,
              expectedReturn: p.dbl('expected_return') ?? 7.0,
              inflation: p.dbl('inflation') ?? 3.0,
              withdrawalRate: p.dbl('withdrawal_rate') ?? 4.0,
              dream: p.str('dream') ?? '',
              setupDone: true,
            ),
      goals: [
        for (final g in goals)
          Goal(
            id: g.str('id')!,
            name: g.str('name') ?? '',
            emoji: g.str('emoji') ?? '🎯',
            target: g.dbl('target') ?? 0.0,
            saved: saved[g.str('id')] ?? 0.0,
            deadline: Dates.parseDate(g.str('deadline')),
            accountId: g.str('account_id'),
            entries: (() {
              final list = [...(byGoal[g.str('id')] ?? const <Json>[])]
                ..sort(
                  (a, b) => (a.str('created_at') ?? '').compareTo(
                    b.str('created_at') ?? '',
                  ),
                );
              return [
                for (final r in list)
                  GoalEntry(
                    r.str('id')!,
                    Dates.parseDate(r.str('created_at'))!,
                    signed(r),
                    r.str('note'),
                  ),
              ];
            })(),
          ),
      ],
      budgets: latestBudgets,
      healthHistory: {
        for (final h in health!)
          h.str('period')!: (h.dbl('total') ?? 0.0).toInt(),
      },
      netWorthHistory: {
        for (final n in netWorth!)
          n.str('period')!:
              (n.dbl('assets') ?? 0.0) - (n.dbl('liabilities') ?? 0.0),
      },
      // Dismissed insights stay device-local; rewards come from the server ledger.
      claimed: {
        ...xp!.map((r) => r.str('reward_key')).whereType<String>(),
        ...local.claimed.where((k) => k.startsWith('dismiss:')),
      },
      checkIns: {
        for (final c in checkIns!)
          if (Dates.parseDate(c.str('day')) != null)
            Dates.parseDate(c.str('day'))!,
      },
      debts: [
        for (final d in debts)
          () {
            final pays = [...(paysByDebt[d.str('id')] ?? const <Json>[])]
              ..sort(
                (a, b) =>
                    (a.str('paid_on') ?? '').compareTo(b.str('paid_on') ?? ''),
              );
            final start = pays.isNotEmpty
                ? (pays.first.dbl('remaining') ?? 0.0) +
                      (pays.first.dbl('amount') ?? 0.0)
                : (d.dbl('remaining') ?? 0.0);
            return Debt(
              id: d.str('id')!,
              name: d.str('name') ?? '',
              total: d.dbl('total') ?? 0.0,
              remaining: d.dbl('remaining') ?? 0.0,
              interest: d.dbl('interest') ?? 0.0,
              monthlyPayment: d.dbl('monthly_payment') ?? 0.0,
              dueDay: d.dbl('due_day')?.toInt(),
              history: [
                (Dates.parseDate(d.str('created_at')) ?? Dates.today(), start),
                for (final pay in pays)
                  (
                    Dates.parseDate(pay.str('paid_on')) ?? Dates.today(),
                    pay.dbl('remaining') ?? 0.0,
                  ),
              ],
            );
          }(),
      ],
      holdings: [
        for (final i in investments)
          Holding(
            id: i.str('id')!,
            name: i.str('name') ?? '',
            type: AssetType.values.firstWhere(
              (e) => e.name == i.str('asset_type'),
              orElse: () => AssetType.other,
            ),
            quantity: i.dbl('quantity') ?? 0.0,
            avgPrice: i.dbl('avg_price') ?? 0.0,
            currentPrice: i.dbl('current_price') ?? 0.0,
          ),
      ],
      recurring: [
        for (final r in recurring)
          RecurringRule(
            id: r.str('id')!,
            type: r.str('type') ?? 'expense',
            amount: r.dbl('amount') ?? 0.0,
            category: r.str('category') ?? '',
            note: r.str('note'),
            walletId: r.str('account_id'),
            dayOfMonth: (r.dbl('day_of_month') ?? 1.0).toInt(),
            start: Dates.parseDate(r.str('starts_on')) ?? Dates.today(),
            lastRun: Dates.parseDate(r.str('last_run')),
          ),
      ],
    );
    if (!kDemo && AccountScope.user == uid)
      JourneyStore.replaceFromServer(next);
    status.value = SyncStatus.synced;
  }

  static void _uploadAll(String uid, JourneyState s) {
    if (s.profile.setupDone) push(profileOp(uid, s.profile));
    for (final g in s.goals) {
      push(goalOp(uid, g));
      if (g.entries.isEmpty && g.saved > 0)
        push(
          contributionOp(
            uid,
            g.id,
            GoalEntry(newId(), Dates.today(), g.saved),
            'deposit',
          ),
        );
      for (final e in g.entries) {
        push(
          contributionOp(
            uid,
            g.id,
            e.copyWith(amount: e.amount.abs()),
            e.amount < 0 ? 'withdraw' : 'deposit',
          ),
        );
      }
    }
    for (final b in s.budgets) {
      push(budgetOp(uid, b));
    }
    for (final k in s.claimed.where((k) => !k.startsWith('dismiss:'))) {
      push(
        JourneyOp(
          'xp_transactions',
          'upsert',
          row: {'user_id': uid, 'reward_key': k, 'xp': 0},
          onConflict: 'user_id,reward_key',
          ignoreDuplicates: true,
        ),
      );
    }
    for (final c in s.checkIns) {
      push(checkInOp(uid, c));
    }
    for (final d in s.debts) {
      push(debtOp(uid, d));
    }
    for (final h in s.holdings) {
      push(holdingOp(uid, h));
    }
    for (final r in s.recurring) {
      push(recurringOp(uid, r));
    }
  }

  // ── Row builders ────────────────────────────────────────────────────────

  static JourneyOp profileOp(String uid, FreedomProfile p) {
    final main = p.dream.contains(' — ')
        ? p.dream.substring(0, p.dream.indexOf(' — '))
        : '';
    return JourneyOp(
      'financial_freedom_profiles',
      'upsert',
      row: {
        'user_id': uid,
        'main_goal': main.trim().isEmpty ? null : main,
        'monthly_income': p.monthlyIncome,
        'income_type': p.incomeType,
        'payday': p.payday,
        'balance': p.balance,
        'savings': p.savings,
        'investments': p.investments,
        'debt': p.debt,
        'essential_expense': p.essentialExpense,
        'passive_income': p.passiveIncome,
        'expected_return': p.expectedReturn,
        'inflation': p.inflation,
        'withdrawal_rate': p.withdrawalRate,
        'dream': p.dream.length > 500 ? p.dream.substring(0, 500) : p.dream,
      },
      onConflict: 'user_id',
    );
  }

  static JourneyOp goalOp(String uid, Goal g) => JourneyOp(
    'financial_goals',
    'upsert',
    row: {
      'id': g.id,
      'user_id': uid,
      'name': g.name,
      'emoji': g.emoji,
      'target': g.target,
      'deadline': g.deadline == null ? null : Dates.iso(g.deadline!),
      'achieved_at': g.done ? DateTime.now().toUtc().toIso8601String() : null,
      'account_id': g.accountId,
    },
    onConflict: 'id',
  );

  static JourneyOp contributionOp(
    String uid,
    String goalId,
    GoalEntry entry,
    String kind,
  ) => JourneyOp(
    'goal_contributions',
    'upsert',
    row: {
      'id': entry.id,
      'goal_id': goalId,
      'user_id': uid,
      'amount': entry.amount.abs(),
      'kind': kind,
      'note': entry.note == null
          ? null
          : (entry.note!.length > 200
                ? entry.note!.substring(0, 200)
                : entry.note),
    },
    onConflict: 'id',
  );

  static JourneyOp budgetOp(String uid, Budget b) => JourneyOp(
    'budgets',
    'upsert',
    row: {
      'user_id': uid,
      'category': b.category,
      'period': YearMonth.now().toString(),
      'amount': b.limit,
    },
    onConflict: 'user_id,category,period',
  );

  /// Removes the category from every period: a pull uses the latest period, so an older row would bring it back.
  static JourneyOp budgetDeleteOp(String uid, String category) => JourneyOp(
    'budgets',
    'delete',
    match: {'user_id': uid, 'category': category},
  );

  static JourneyOp checkInOp(String uid, DateTime day) => JourneyOp(
    'financial_check_ins',
    'upsert',
    row: {'user_id': uid, 'day': Dates.iso(day)},
    onConflict: 'user_id,day',
    ignoreDuplicates: true,
  );

  static JourneyOp healthOp(String uid, String month, HealthScore h) =>
      JourneyOp(
        'financial_health_scores',
        'upsert',
        row: {
          'user_id': uid,
          'period': month,
          'total': h.total,
          'spending': h.spending,
          'saving': h.saving,
          'emergency': h.emergency,
          'debt': h.debt,
          'investing': h.investing,
        },
        onConflict: 'user_id,period',
      );

  static JourneyOp netWorthOp(String uid, String month, NetWorth nw) =>
      JourneyOp(
        'net_worth_snapshots',
        'upsert',
        row: {
          'user_id': uid,
          'period': month,
          'assets': nw.assets,
          'liabilities': nw.liabilities,
        },
        onConflict: 'user_id,period',
      );

  static JourneyOp debtOp(String uid, Debt d) => JourneyOp(
    'debts',
    'upsert',
    row: {
      'id': d.id,
      'user_id': uid,
      'name': d.name,
      'total': d.total,
      'remaining': d.remaining,
      'interest': d.interest,
      'monthly_payment': d.monthlyPayment,
      'due_day': d.dueDay,
    },
    onConflict: 'id',
  );

  static JourneyOp debtPaymentOp(
    String uid,
    String debtId,
    double amount,
    double remaining,
  ) => JourneyOp(
    'debt_payments',
    'upsert',
    row: {
      'id': newId(),
      'debt_id': debtId,
      'user_id': uid,
      'amount': amount,
      'remaining': remaining,
      'paid_on': Dates.iso(Dates.today()),
    },
    onConflict: 'id',
  );

  static JourneyOp holdingOp(String uid, Holding h) => JourneyOp(
    'investments',
    'upsert',
    row: {
      'id': h.id,
      'user_id': uid,
      'name': h.name,
      'asset_type': h.type.name,
      'quantity': h.quantity,
      'avg_price': h.avgPrice,
      'current_price': h.currentPrice,
    },
    onConflict: 'id',
  );

  static JourneyOp recurringOp(String uid, RecurringRule r) => JourneyOp(
    'recurring_transactions',
    'upsert',
    row: {
      'id': r.id,
      'user_id': uid,
      'type': r.type,
      'amount': r.amount,
      'category': r.category,
      'note': r.note == null
          ? null
          : (r.note!.length > 300 ? r.note!.substring(0, 300) : r.note),
      'account_id': r.walletId,
      'day_of_month': r.dayOfMonth,
      'starts_on': Dates.iso(r.start),
      'last_run': r.lastRun == null ? null : Dates.iso(r.lastRun!),
    },
    onConflict: 'id',
  );

  static JourneyOp deleteById(String table, String id) =>
      JourneyOp(table, 'delete', match: {'id': id});
}
