import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/constants/rank_config.dart';
import '../../core/model/models.dart';
import '../../core/services/local_stores.dart';
import '../../core/services/prefs.dart';
import '../../core/services/user_stats_service.dart';
import '../../core/ui/overlays.dart';
import '../../core/util/format.dart';
import '../../core/util/json.dart';
import '../../core/util/year_month.dart';
import '../auth/auth_store.dart';
import '../cashflow/cashflow_logic.dart';
import '../liferank/life_rank.dart';
import 'insights.dart';
import 'journey_sync.dart';

// ── Models ──────────────────────────────────────────────────────────────────

/// One deposit (+) or withdrawal (−) recorded against a goal.
class GoalEntry {
  final String id;
  final DateTime date;
  final double amount;
  final String? note;
  const GoalEntry(this.id, this.date, this.amount, [this.note]);

  GoalEntry copyWith({double? amount}) =>
      GoalEntry(id, date, amount ?? this.amount, note);
}

/// A savings goal. [saved] is money the user *allocated* to it (sum of [entries]) — not a bank
/// balance. [accountId] optionally links the account where that money actually sits.
class Goal {
  final String id;
  final String name;
  final String emoji;
  final double target;
  final double saved;
  final DateTime? deadline;
  final String? accountId;
  final List<GoalEntry> entries;

  const Goal({
    required this.id,
    required this.name,
    required this.emoji,
    required this.target,
    required this.saved,
    this.deadline,
    this.accountId,
    this.entries = const [],
  });

  double get progress => target <= 0 ? 0 : (saved / target).clamp(0.0, 1.0);
  bool get done => target > 0 && saved >= target;
  double get remaining => math.max(0.0, target - saved);

  /// Weekly and monthly amounts needed to reach the target by the deadline (null without one).
  (double, double)? suggestedContribution([DateTime? today]) {
    final d = deadline;
    if (d == null) return null;
    if (done) return (0.0, 0.0);
    final t = today ?? Dates.today();
    final days = math.max(1, Dates.daysBetween(t, d));
    final weeks = math.max(1.0, (days / 7.0).ceilToDouble());
    final months = math.max(1.0, (days / 30.44).ceilToDouble());
    return (remaining / weeks, remaining / months);
  }

  Goal copyWith({
    String? name,
    String? emoji,
    double? target,
    double? saved,
    Object? deadline = _keep,
    Object? accountId = _keep,
    List<GoalEntry>? entries,
  }) => Goal(
    id: id,
    name: name ?? this.name,
    emoji: emoji ?? this.emoji,
    target: target ?? this.target,
    saved: saved ?? this.saved,
    deadline: identical(deadline, _keep)
        ? this.deadline
        : deadline as DateTime?,
    accountId: identical(accountId, _keep)
        ? this.accountId
        : accountId as String?,
    entries: entries ?? this.entries,
  );
}

const Object _keep = Object();

/// Money allocated to goals linked to [accountId] (to compare with that account's recorded balance).
double allocatedTo(List<Goal> goals, String accountId) => goals
    .where((g) => g.accountId == accountId)
    .fold(0.0, (a, g) => a + g.saved);

class Budget {
  final String category;
  final double limit;
  const Budget(this.category, this.limit);
}

/// A tracked debt; [history] keeps (date, remaining) so the payoff path can be shown.
class Debt {
  final String id;
  final String name;
  final double total;
  final double remaining;
  final double interest;
  final double monthlyPayment;
  final int? dueDay;
  final List<(DateTime, double)> history;

  const Debt({
    required this.id,
    required this.name,
    required this.total,
    required this.remaining,
    this.interest = 0.0,
    this.monthlyPayment = 0.0,
    this.dueDay,
    this.history = const [],
  });

  bool get paidOff => remaining <= 0;
  double get progress =>
      total <= 0 ? 1 : (1 - remaining / total).clamp(0.0, 1.0);

  /// Months left at the current payment (ignores interest when the payment can't cover it).
  int? get monthsLeft {
    if (paidOff) return 0;
    if (monthlyPayment <= 0) return null;
    final r = interest / 100 / 12;
    var left = remaining;
    for (var m = 1; m <= 600; m++) {
      left = left * (1 + r) - monthlyPayment;
      if (left <= 0) return m;
    }
    return null;
  }

  Debt copyWith({
    double? remaining,
    List<(DateTime, double)>? history,
    String? name,
    double? total,
    double? interest,
    double? monthlyPayment,
    Object? dueDay = _keep,
  }) => Debt(
    id: id,
    name: name ?? this.name,
    total: total ?? this.total,
    remaining: remaining ?? this.remaining,
    interest: interest ?? this.interest,
    monthlyPayment: monthlyPayment ?? this.monthlyPayment,
    dueDay: identical(dueDay, _keep) ? this.dueDay : dueDay as int?,
    history: history ?? this.history,
  );
}

/// Monthly recurring transaction (salary, rent, subscriptions).
class RecurringRule {
  final String id;
  final String type;
  final double amount;
  final String category;
  final String? note;
  final String? walletId;
  final int dayOfMonth;
  final DateTime start;
  final DateTime? lastRun;

  const RecurringRule({
    required this.id,
    required this.type,
    required this.amount,
    required this.category,
    this.note,
    this.walletId,
    required this.dayOfMonth,
    required this.start,
    this.lastRun,
  });

  RecurringRule copyWith({DateTime? lastRun}) => RecurringRule(
    id: id,
    type: type,
    amount: amount,
    category: category,
    note: note,
    walletId: walletId,
    dayOfMonth: dayOfMonth,
    start: start,
    lastRun: lastRun ?? this.lastRun,
  );

  /// Occurrence dates not yet recorded, up to [today] (catch-up capped at 3 months).
  List<DateTime> dueDates([DateTime? today]) {
    final t = today ?? Dates.today();
    final out = <DateTime>[];
    var m = YearMonth.from(
      lastRun != null ? Dates.addDays(lastRun!, 1) : start,
    );
    final endMonth = YearMonth.from(t);
    while (!m.isAfter(endMonth) && out.length < 3) {
      final d = m.atDay(dayOfMonth.clamp(1, m.lengthOfMonth));
      if (!d.isBefore(start) &&
          (lastRun == null || d.isAfter(lastRun!)) &&
          !d.isAfter(t))
        out.add(d);
      m = m.plusMonths(1);
    }
    return out;
  }
}

enum AssetType {
  stock('Saham', '📈'),
  crypto('Kripto', '🪙'),
  gold('Emas', '🥇'),
  fund('Reksa dana', '🧺'),
  other('Lainnya', '💼');

  final String label;
  final String emoji;
  const AssetType(this.label, this.emoji);
}

/// Investment tracking only — no trading.
class Holding {
  final String id;
  final String name;
  final AssetType type;
  final double quantity;
  final double avgPrice;
  final double currentPrice;
  const Holding({
    required this.id,
    required this.name,
    required this.type,
    required this.quantity,
    required this.avgPrice,
    required this.currentPrice,
  });

  double get cost => quantity * avgPrice;
  double get value => quantity * currentPrice;
  double get profit => value - cost;
  double get profitPct => cost > 0 ? profit / cost * 100 : 0.0;
}

/// Answers from the Financial Freedom setup (onboarding steps 2–5).
class FreedomProfile {
  final double monthlyIncome;
  final String incomeType;
  final int payday;
  final double balance;
  final double savings;
  final double investments;
  final double debt;
  final double essentialExpense;
  final double passiveIncome;
  final double expectedReturn;
  final double inflation;
  final double withdrawalRate;
  final String dream;
  final bool setupDone;

  const FreedomProfile({
    this.monthlyIncome = 0.0,
    this.incomeType = 'salary',
    this.payday = 25,
    this.balance = 0.0,
    this.savings = 0.0,
    this.investments = 0.0,
    this.debt = 0.0,
    this.essentialExpense = 0.0,
    this.passiveIncome = 0.0,
    this.expectedReturn = 7.0,
    this.inflation = 3.0,
    this.withdrawalRate = 4.0,
    this.dream = '',
    this.setupDone = false,
  });

  FreedomProfile copyWith({
    double? monthlyIncome,
    String? incomeType,
    int? payday,
    double? balance,
    double? savings,
    double? investments,
    double? debt,
    double? essentialExpense,
    double? passiveIncome,
    double? expectedReturn,
    double? inflation,
    double? withdrawalRate,
    String? dream,
    bool? setupDone,
  }) => FreedomProfile(
    monthlyIncome: monthlyIncome ?? this.monthlyIncome,
    incomeType: incomeType ?? this.incomeType,
    payday: payday ?? this.payday,
    balance: balance ?? this.balance,
    savings: savings ?? this.savings,
    investments: investments ?? this.investments,
    debt: debt ?? this.debt,
    essentialExpense: essentialExpense ?? this.essentialExpense,
    passiveIncome: passiveIncome ?? this.passiveIncome,
    expectedReturn: expectedReturn ?? this.expectedReturn,
    inflation: inflation ?? this.inflation,
    withdrawalRate: withdrawalRate ?? this.withdrawalRate,
    dream: dream ?? this.dream,
    setupDone: setupDone ?? this.setupDone,
  );

  @override
  bool operator ==(Object other) =>
      other is FreedomProfile &&
      monthlyIncome == other.monthlyIncome &&
      incomeType == other.incomeType &&
      payday == other.payday &&
      balance == other.balance &&
      savings == other.savings &&
      investments == other.investments &&
      debt == other.debt &&
      essentialExpense == other.essentialExpense &&
      passiveIncome == other.passiveIncome &&
      expectedReturn == other.expectedReturn &&
      inflation == other.inflation &&
      withdrawalRate == other.withdrawalRate &&
      dream == other.dream &&
      setupDone == other.setupDone;

  @override
  int get hashCode => Object.hash(
    monthlyIncome,
    incomeType,
    payday,
    balance,
    savings,
    investments,
    debt,
    essentialExpense,
    passiveIncome,
    dream,
    setupDone,
  );
}

class JourneyState {
  final List<Goal> goals;
  final List<Budget> budgets;
  final FreedomProfile profile;
  final Set<DateTime> checkIns;

  /// Keys of rewards already paid out (quests, achievements), so XP is never farmed twice.
  final Set<String> claimed;

  /// Month ("yyyy-MM") → day the streak shield was used.
  final Map<String, DateTime> shields;

  /// Month ("yyyy-MM") → health score snapshot, for "vs last month".
  final Map<String, int> healthHistory;
  final Map<String, double> netWorthHistory;

  /// Set when the user skips the freedom setup for now.
  final bool setupSkipped;
  final List<RecurringRule> recurring;
  final AutoSaveRule? autoSave;
  final List<Debt> debts;
  final List<Holding> holdings;

  const JourneyState({
    this.goals = const [],
    this.budgets = const [],
    this.profile = const FreedomProfile(),
    this.checkIns = const {},
    this.claimed = const {},
    this.shields = const {},
    this.healthHistory = const {},
    this.netWorthHistory = const {},
    this.setupSkipped = false,
    this.recurring = const [],
    this.autoSave,
    this.debts = const [],
    this.holdings = const [],
  });

  /// Tracked debts/holdings override the rough numbers typed during setup.
  double get totalDebt => debts.isNotEmpty
      ? debts.fold(0.0, (a, d) => a + math.max(0.0, d.remaining))
      : profile.debt;
  double get totalInvestments => holdings.isNotEmpty
      ? holdings.fold(0.0, (a, h) => a + h.value)
      : profile.investments;

  bool get isEmpty =>
      goals.isEmpty &&
      budgets.isEmpty &&
      profile == const FreedomProfile() &&
      checkIns.isEmpty &&
      claimed.isEmpty &&
      shields.isEmpty &&
      healthHistory.isEmpty &&
      netWorthHistory.isEmpty &&
      !setupSkipped &&
      recurring.isEmpty &&
      autoSave == null &&
      debts.isEmpty &&
      holdings.isEmpty;

  JourneyState copyWith({
    List<Goal>? goals,
    List<Budget>? budgets,
    FreedomProfile? profile,
    Set<DateTime>? checkIns,
    Set<String>? claimed,
    Map<String, DateTime>? shields,
    Map<String, int>? healthHistory,
    Map<String, double>? netWorthHistory,
    bool? setupSkipped,
    List<RecurringRule>? recurring,
    Object? autoSave = _keep,
    List<Debt>? debts,
    List<Holding>? holdings,
  }) => JourneyState(
    goals: goals ?? this.goals,
    budgets: budgets ?? this.budgets,
    profile: profile ?? this.profile,
    checkIns: checkIns ?? this.checkIns,
    claimed: claimed ?? this.claimed,
    shields: shields ?? this.shields,
    healthHistory: healthHistory ?? this.healthHistory,
    netWorthHistory: netWorthHistory ?? this.netWorthHistory,
    setupSkipped: setupSkipped ?? this.setupSkipped,
    recurring: recurring ?? this.recurring,
    autoSave: identical(autoSave, _keep)
        ? this.autoSave
        : autoSave as AutoSaveRule?,
    debts: debts ?? this.debts,
    holdings: holdings ?? this.holdings,
  );
}

// ── Store (local, per account) ────────────────────────────────────────────

class JourneyStore extends ChangeNotifier {
  JourneyStore._();
  static final JourneyStore instance = JourneyStore._();

  JourneyState _state = const JourneyState();
  JourneyState get state => _state;
  static JourneyState get current => instance._state;

  String? _loadedFor;

  static String _key() => 'journey_v1:${AccountScope.user ?? 'guest'}';

  static void ensureLoaded() => instance._ensureLoaded();

  void _ensureLoaded() {
    final owner = AccountScope.user ?? 'guest';
    if (_loadedFor == owner) return;
    _loadedFor = owner;
    _state = _decode(Prefs.getString(_key()));
    notifyListeners();
  }

  /// Signed-in user for server writes (null = guest, local only).
  static String? get _uid => AccountScope.user;

  static void _sync(JourneyOp Function(String uid) op) {
    final u = _uid;
    if (u != null) JourneySync.push(op(u));
  }

  /// Server copy after a pull (local-only fields such as auto-save are kept by the caller).
  static void replaceFromServer(JourneyState next) => _update((_) => next);

  static void _update(JourneyState Function(JourneyState) f) {
    final i = instance;
    i._ensureLoaded();
    final next = f(i._state);
    i._state = next;
    Prefs.setString(_key(), _encode(next));
    i.notifyListeners();
  }

  static void saveProfile(FreedomProfile p) {
    _update((s) => s.copyWith(profile: p.copyWith(setupDone: true)));
    _sync((u) => JourneySync.profileOp(u, p));
  }

  static void upsertGoal(Goal g) {
    _update((s) {
      final list = [...s.goals];
      final i = list.indexWhere((e) => e.id == g.id);
      if (i >= 0) {
        list[i] = g;
      } else {
        list.add(g);
      }
      return s.copyWith(goals: list);
    });
    _sync((u) => JourneySync.goalOp(u, g));
  }

  static void newGoal(
    String name,
    String emoji,
    double target,
    DateTime? deadline, [
    String? accountId,
  ]) => upsertGoal(
    Goal(
      id: newId(),
      name: name,
      emoji: emoji,
      target: target,
      saved: 0.0,
      deadline: deadline,
      accountId: accountId,
    ),
  );

  static void deleteGoal(String id) {
    _update(
      (s) => s.copyWith(goals: s.goals.where((g) => g.id != id).toList()),
    );
    _sync((u) => JourneySync.deleteById('financial_goals', id));
  }

  static void setBudget(String category, double limit) {
    _update((s) {
      final rest = s.budgets
          .where((b) => b.category.toLowerCase() != category.toLowerCase())
          .toList();
      return s.copyWith(
        budgets: limit > 0 ? [...rest, Budget(category, limit)] : rest,
      );
    });
    _sync(
      (u) => limit > 0
          ? JourneySync.budgetOp(u, Budget(category, limit))
          : JourneySync.budgetDeleteOp(u, category),
    );
  }

  static void upsertDebt(Debt d) {
    _update((s) {
      final list = [...s.debts];
      final i = list.indexWhere((e) => e.id == d.id);
      if (i >= 0) {
        list[i] = d;
      } else {
        list.add(d);
      }
      return s.copyWith(debts: list);
    });
    _sync((u) => JourneySync.debtOp(u, d));
  }

  static void newDebt(
    String name,
    double total,
    double remaining,
    double interest,
    double monthly,
    int? dueDay,
  ) => upsertDebt(
    Debt(
      id: newId(),
      name: name,
      total: total,
      remaining: remaining,
      interest: interest,
      monthlyPayment: monthly,
      dueDay: dueDay,
      history: [(Dates.today(), remaining)],
    ),
  );

  static void deleteDebt(String id) {
    _update(
      (s) => s.copyWith(debts: s.debts.where((d) => d.id != id).toList()),
    );
    _sync((u) => JourneySync.deleteById('debts', id));
  }

  /// Records a payment; paying a debt off is celebrated by the Debt Free achievement when none remain.
  static void payDebt(Debt d, double amount) {
    final left = math.max(0.0, d.remaining - amount);
    upsertDebt(
      d.copyWith(
        remaining: left,
        history: [...d.history, (Dates.today(), left)],
      ),
    );
    _sync(
      (u) => JourneySync.debtPaymentOp(
        u,
        d.id,
        math.min(amount, d.remaining),
        left,
      ),
    );
  }

  static void upsertHolding(Holding h) {
    _update((s) {
      final list = [...s.holdings];
      final i = list.indexWhere((e) => e.id == h.id);
      if (i >= 0) {
        list[i] = h;
      } else {
        list.add(h);
      }
      return s.copyWith(holdings: list);
    });
    _sync((u) => JourneySync.holdingOp(u, h));
  }

  static void deleteHolding(String id) {
    _update(
      (s) => s.copyWith(holdings: s.holdings.where((h) => h.id != id).toList()),
    );
    _sync((u) => JourneySync.deleteById('investments', id));
  }

  static void checkIn([DateTime? day]) {
    final d = day ?? Dates.today();
    _update((s) => s.copyWith(checkIns: {...s.checkIns, d}));
    _sync((u) => JourneySync.checkInOp(u, d));
  }

  static void recordHealth(String month, HealthScore score) {
    if (current.healthHistory[month] == score.total) return;
    _update(
      (s) =>
          s.copyWith(healthHistory: {...s.healthHistory, month: score.total}),
    );
    _sync((u) => JourneySync.healthOp(u, month, score));
  }

  static void recordNetWorth(String month, NetWorth nw) {
    if (current.netWorthHistory[month] == nw.value) return;
    _update(
      (s) =>
          s.copyWith(netWorthHistory: {...s.netWorthHistory, month: nw.value}),
    );
    _sync((u) => JourneySync.netWorthOp(u, month, nw));
  }

  static void skipSetup() => _update((s) => s.copyWith(setupSkipped: true));

  static void setAutoSave(AutoSaveRule? rule) =>
      _update((s) => s.copyWith(autoSave: rule));

  static void dismiss(String key) =>
      _update((s) => s.copyWith(claimed: {...s.claimed, 'dismiss:$key'}));

  /// Moves the auto-save share of a new income into its goal; returns the amount moved.
  static Future<double> applyAutoSave(double income) async {
    ensureLoaded();
    final rule = current.autoSave;
    if (rule == null) return 0.0;
    Goal? goal;
    for (final g in current.goals) {
      if (g.id == rule.goalId && !g.done) goal = g;
    }
    if (goal == null) return 0.0;
    final amount = (income * rule.percent / 100 / 1000).round() * 1000.0;
    if (amount <= 0) return 0.0;
    await contribute(goal, amount);
    return amount;
  }

  static void addRecurring(RecurringRule r) {
    _update((s) => s.copyWith(recurring: [...s.recurring, r]));
    _sync((u) => JourneySync.recurringOp(u, r));
  }

  static void deleteRecurring(String id) {
    _update(
      (s) =>
          s.copyWith(recurring: s.recurring.where((r) => r.id != id).toList()),
    );
    _sync((u) => JourneySync.deleteById('recurring_transactions', id));
  }

  static void markRecurringRun(String id, DateTime day) {
    _update(
      (s) => s.copyWith(
        recurring: [
          for (final r in s.recurring)
            r.id == id ? r.copyWith(lastRun: day) : r,
        ],
      ),
    );
    for (final r in current.recurring) {
      if (r.id == id) _sync((u) => JourneySync.recurringOp(u, r));
    }
  }

  static bool isClaimed(String key) => current.claimed.contains(key);

  /// Pays [xp] financial XP once for [key]; returns false when it was already claimed.
  static Future<bool> claim(String key, int xp) async {
    ensureLoaded();
    if (isClaimed(key)) return false;
    _update((s) => s.copyWith(claimed: {...s.claimed, key}));
    final user = AuthStore.current.userId;
    if (user == null) return true;
    // The server ledger is unique per key: a reward already paid on another device is not paid again.
    if (!await JourneySync.claimOnServer(key, xp)) return false;
    // Each healthy money habit grows the matching life stat (habit, knowledge or finance).
    final column = statForReward(key).column;
    final stats = await UserStatsService.updateCategoryXp(user, column, xp);
    // Offline: the ledger row is queued, so keep the XP too and add it once back online.
    if (stats != null) {
      AuthStore.instance.updateStats(stats);
      await PendingXp.flush(
        user,
      ); // back online: settle anything earned offline
    } else {
      PendingXp.add(user, key, column, xp);
    }
    return true;
  }

  /// Pays [xp] at most [perDay] times a day for [prefix] (keys "prefix:date:n"), so self-reported
  /// activities can't be tapped for unlimited rank. Returns the XP actually paid (0 when capped).
  static Future<int> claimDaily(String prefix, int xp, int perDay) async {
    ensureLoaded();
    final today = Dates.iso(Dates.today());
    final used = current.claimed
        .where((k) => k.startsWith('$prefix:$today:'))
        .length;
    if (used >= perDay || xp <= 0) return 0;
    return await claim('$prefix:$today:$used', xp) ? xp : 0;
  }

  /// Adds money to a goal; the first contribution of the day also pays "save money" XP.
  static Future<void> contribute(
    Goal goal,
    double amount, [
    String? note,
  ]) async {
    final entry = GoalEntry(newId(), Dates.today(), amount, note);
    final updated = goal.copyWith(
      saved: goal.saved + amount,
      entries: [...goal.entries, entry],
    );
    upsertGoal(updated);
    _sync((u) => JourneySync.contributionOp(u, goal.id, entry, 'deposit'));
    await claim('save:${Dates.iso(Dates.today())}', Xp.save);
    if (!goal.done && updated.done) await claim('goal:${goal.id}', Xp.goal);
  }

  /// Takes money back out of a goal, transparently recorded (no XP; capped at what was allocated).
  static void withdraw(Goal goal, double amount, [String? note]) {
    final take = math.min(amount, goal.saved);
    if (take <= 0) return;
    final entry = GoalEntry(newId(), Dates.today(), -take, note);
    upsertGoal(
      goal.copyWith(
        saved: goal.saved - take,
        entries: [...goal.entries, entry],
      ),
    );
    _sync(
      (u) => JourneySync.contributionOp(
        u,
        goal.id,
        entry.copyWith(amount: take),
        'withdraw',
      ),
    );
  }

  // JSON (hand-written like the rest of the app's local stores)
  static String _encode(JourneyState s) => jsonEncode({
    'goals': [
      for (final g in s.goals)
        {
          'id': g.id,
          'name': g.name,
          'emoji': g.emoji,
          'target': g.target,
          'saved': g.saved,
          'deadline': g.deadline == null ? null : Dates.iso(g.deadline!),
          'accountId': g.accountId,
          'entries': [
            for (final e in g.entries)
              {
                'id': e.id,
                'date': Dates.iso(e.date),
                'amount': e.amount,
                'note': e.note,
              },
          ],
        },
    ],
    'budgets': [
      for (final b in s.budgets) {'category': b.category, 'limit': b.limit},
    ],
    'profile': {
      'monthlyIncome': s.profile.monthlyIncome,
      'incomeType': s.profile.incomeType,
      'payday': s.profile.payday,
      'balance': s.profile.balance,
      'savings': s.profile.savings,
      'investments': s.profile.investments,
      'debt': s.profile.debt,
      'essentialExpense': s.profile.essentialExpense,
      'passiveIncome': s.profile.passiveIncome,
      'expectedReturn': s.profile.expectedReturn,
      'inflation': s.profile.inflation,
      'withdrawalRate': s.profile.withdrawalRate,
      'dream': s.profile.dream,
      'setupDone': s.profile.setupDone,
    },
    'checkIns': s.checkIns.map(Dates.iso).toList(),
    'claimed': s.claimed.toList(),
    'shields': s.shields.map((k, v) => MapEntry(k, Dates.iso(v))),
    'healthHistory': s.healthHistory,
    'netWorthHistory': s.netWorthHistory,
    'setupSkipped': s.setupSkipped,
    'autoSave': s.autoSave == null
        ? null
        : {'goalId': s.autoSave!.goalId, 'percent': s.autoSave!.percent},
    'recurring': [
      for (final r in s.recurring)
        {
          'id': r.id,
          'type': r.type,
          'amount': r.amount,
          'category': r.category,
          'note': r.note,
          'walletId': r.walletId,
          'dayOfMonth': r.dayOfMonth,
          'start': Dates.iso(r.start),
          'lastRun': r.lastRun == null ? null : Dates.iso(r.lastRun!),
        },
    ],
    'debts': [
      for (final d in s.debts)
        {
          'id': d.id,
          'name': d.name,
          'total': d.total,
          'remaining': d.remaining,
          'interest': d.interest,
          'monthlyPayment': d.monthlyPayment,
          'dueDay': d.dueDay,
          'history': [
            for (final h in d.history)
              {'date': Dates.iso(h.$1), 'remaining': h.$2},
          ],
        },
    ],
    'holdings': [
      for (final h in s.holdings)
        {
          'id': h.id,
          'name': h.name,
          'type': h.type.name,
          'quantity': h.quantity,
          'avgPrice': h.avgPrice,
          'currentPrice': h.currentPrice,
        },
    ],
  });

  static JourneyState _decode(String? raw) {
    if (raw == null) return const JourneyState();
    try {
      final o = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final p = o.obj('profile');
      List<Json> list(String k) => jsonObjects(o[k]);
      DateTime d(Object? v) => Dates.parseDate(v?.toString()) ?? Dates.today();
      DateTime? dn(Object? v) => (v == null || v.toString() == 'null')
          ? null
          : Dates.parseDate(v.toString());
      return JourneyState(
        goals: [
          for (final g in list('goals'))
            Goal(
              id: g.str('id')!,
              name: g.str('name') ?? '',
              emoji: g.str('emoji') ?? '🎯',
              target: g.dbl('target') ?? 0.0,
              saved: g.dbl('saved') ?? 0.0,
              deadline: dn(g['deadline']),
              accountId: g.str('accountId') == 'null'
                  ? null
                  : g.str('accountId'),
              entries: [
                for (final e in jsonObjects(g['entries']))
                  GoalEntry(
                    e.str('id')!,
                    d(e['date']),
                    e.dbl('amount') ?? 0.0,
                    e.str('note') == 'null' ? null : e.str('note'),
                  ),
              ],
            ),
        ],
        budgets: [
          for (final b in list('budgets'))
            Budget(b.str('category') ?? '', b.dbl('limit') ?? 0.0),
        ],
        profile: p == null
            ? const FreedomProfile()
            : FreedomProfile(
                monthlyIncome: p.dbl('monthlyIncome') ?? 0.0,
                incomeType: p.str('incomeType') ?? 'salary',
                payday: (p.dbl('payday') ?? 25.0).toInt(),
                balance: p.dbl('balance') ?? 0.0,
                savings: p.dbl('savings') ?? 0.0,
                investments: p.dbl('investments') ?? 0.0,
                debt: p.dbl('debt') ?? 0.0,
                essentialExpense: p.dbl('essentialExpense') ?? 0.0,
                passiveIncome: p.dbl('passiveIncome') ?? 0.0,
                expectedReturn: p.dbl('expectedReturn') ?? 7.0,
                inflation: p.dbl('inflation') ?? 3.0,
                withdrawalRate: p.dbl('withdrawalRate') ?? 4.0,
                dream: p.str('dream') ?? '',
                setupDone: p.str('setupDone') == 'true',
              ),
        checkIns: {for (final v in (o['checkIns'] as List? ?? const [])) d(v)},
        claimed: {
          for (final v in (o['claimed'] as List? ?? const [])) v.toString(),
        },
        shields: {
          for (final e
              in (o.obj('shields') ?? const <String, dynamic>{}).entries)
            e.key: d(e.value),
        },
        healthHistory: {
          for (final e
              in (o.obj('healthHistory') ?? const <String, dynamic>{}).entries)
            e.key: (asDoubleOrNull(e.value) ?? 0).toInt(),
        },
        netWorthHistory: {
          for (final e
              in (o.obj('netWorthHistory') ?? const <String, dynamic>{})
                  .entries)
            e.key: asDoubleOrNull(e.value) ?? 0.0,
        },
        setupSkipped: o.str('setupSkipped') == 'true',
        autoSave: o.obj('autoSave') == null
            ? null
            : AutoSaveRule(
                o.obj('autoSave')!.str('goalId') ?? '',
                (o.obj('autoSave')!.dbl('percent') ?? 0.0).toInt(),
              ),
        recurring: [
          for (final r in list('recurring'))
            RecurringRule(
              id: r.str('id')!,
              type: r.str('type') ?? 'expense',
              amount: r.dbl('amount') ?? 0.0,
              category: r.str('category') ?? '',
              note: r.str('note') == 'null' ? null : r.str('note'),
              walletId: r.str('walletId') == 'null' ? null : r.str('walletId'),
              dayOfMonth: (r.dbl('dayOfMonth') ?? 1.0).toInt(),
              start: dn(r['start']) ?? Dates.today(),
              lastRun: dn(r['lastRun']),
            ),
        ],
        debts: [
          for (final x in list('debts'))
            Debt(
              id: x.str('id')!,
              name: x.str('name') ?? '',
              total: x.dbl('total') ?? 0.0,
              remaining: x.dbl('remaining') ?? 0.0,
              interest: x.dbl('interest') ?? 0.0,
              monthlyPayment: x.dbl('monthlyPayment') ?? 0.0,
              dueDay: x.dbl('dueDay')?.toInt(),
              history: [
                for (final h in jsonObjects(x['history']))
                  (d(h['date']), h.dbl('remaining') ?? 0.0),
              ],
            ),
        ],
        holdings: [
          for (final h in list('holdings'))
            Holding(
              id: h.str('id')!,
              name: h.str('name') ?? '',
              type: AssetType.values.firstWhere(
                (e) => e.name == h.str('type'),
                orElse: () => AssetType.other,
              ),
              quantity: h.dbl('quantity') ?? 0.0,
              avgPrice: h.dbl('avgPrice') ?? 0.0,
              currentPrice: h.dbl('currentPrice') ?? 0.0,
            ),
        ],
      );
    } catch (_) {
      return const JourneyState();
    }
  }

  /// Account switch: forget the in-memory copy so the next account reloads its own.
  static void onAccountChanged() {
    final i = instance;
    i._loadedFor = null;
    i._state = const JourneyState();
    i.notifyListeners();
  }
}

// ── XP, levels ──────────────────────────────────────────────────────────────

/// XP earned while offline, per account, added to the stats on the next successful sync.
class PendingXp {
  PendingXp._();

  static String _key(String user) => 'pending_xp_v1:$user';

  static List<(String, String, int)> _load(String user) {
    final out = <(String, String, int)>[];
    for (final row in Prefs.getStringList(_key(user)) ?? const <String>[]) {
      final p = row.split('|');
      if (p.length == 3) {
        final xp = int.tryParse(p[2]);
        if (xp != null) out.add((p[0], p[1], xp));
      }
    }
    return out;
  }

  static void _save(String user, List<(String, String, int)> rows) =>
      Prefs.setStringList(
        _key(user),
        rows.map((r) => '${r.$1}|${r.$2}|${r.$3}').toList(),
      );

  static void add(String user, String reward, String column, int xp) {
    final rows = _load(user);
    if (rows.every((r) => r.$1 != reward))
      _save(user, [...rows, (reward, column, xp)]);
  }

  /// Adds queued XP; stops at the first failure and keeps the rest for next time.
  static Future<void> flush(String user) async {
    var rows = _load(user);
    while (rows.isNotEmpty) {
      final (_, column, xp) = rows.first;
      final stats = await UserStatsService.updateCategoryXp(user, column, xp);
      if (stats == null) return;
      if (AuthStore.current.userId == user)
        AuthStore.instance.updateStats(stats);
      rows = rows.sublist(1);
      _save(user, rows);
    }
  }
}

class Xp {
  Xp._();
  static const int trackDay = 20;
  static const int checkIn = 10;
  static const int balanceCheck = 5;
  static const int dailyChest = 50;
  static const int budgetDay = 25;
  static const int save = 30;
  static const int weekly = 100;
  static const int monthlyReview = 150;
  static const int goal = 250;

  /// Self-checked quest from the quiz plan.
  static const int personal = 10;
}

class Level {
  final int number;
  final String title;
  final String badge;
  final int minXp;
  final String unlock;
  const Level(this.number, this.title, this.badge, this.minXp, this.unlock);
}

const _levelUnlocks = [
  'Pencatatan & dashboard',
  'Quest harian',
  'Budget per kategori',
  'Goals & simulasi',
  'Pelacakan investasi',
  'Target net worth lanjutan',
  'Review bulanan lanjutan',
  'Semua fitur & badge emas',
];

/// Journey levels are the rank ladder itself (same names, emoji and XP), never a second ladder.
final List<Level> levels = [
  for (var i = 0; i < RankConfig.ranks.length; i++)
    Level(
      i + 1,
      RankConfig.ranks[i].name,
      RankConfig.ranks[i].emoji,
      RankConfig.ranks[i].minXp,
      _levelUnlocks[i],
    ),
];

class LevelProgress {
  final Level level;
  final Level? next;
  final int xp;
  const LevelProgress(this.level, this.next, this.xp);

  int get inLevel => xp - level.minXp;
  int get span => (next?.minXp ?? (level.minXp + 1)) - level.minXp;
  double get progress => next == null ? 1.0 : (inLevel / span).clamp(0.0, 1.0);
}

LevelProgress levelFor(int xp) {
  var i = 0;
  for (var k = 0; k < levels.length; k++) {
    if (xp >= levels[k].minXp) i = k;
  }
  return LevelProgress(
    levels[i],
    i + 1 < levels.length ? levels[i + 1] : null,
    xp,
  );
}

// ── Calculations ────────────────────────────────────────────────────────────

class MonthSummary {
  final double income;
  final double expense;
  final double saving;
  final double investment;
  const MonthSummary(this.income, this.expense, this.saving, this.investment);

  double get saved => income - expense;
  double? get savingRate => income > 0 ? saved / income * 100 : null;
}

const String transferCategory = 'Transfer';
const String refundCategory = 'Refund';

extension TransactionKindX on TransactionModel {
  /// Transfers move money between your own accounts: never income or spending.
  bool get isTransfer =>
      (category ?? '').toLowerCase() == transferCategory.toLowerCase();

  /// Refunds give spending back: they reduce expense instead of counting as income.
  bool get isRefund =>
      type == 'income' &&
      (category ?? '').toLowerCase() == refundCategory.toLowerCase();
}

MonthSummary monthSummary(List<TransactionModel> txs, [YearMonth? month]) {
  final mo = month ?? YearMonth.now();
  final m = txs
      .where((t) => YearMonth.from(t.date) == mo && !t.isTransfer)
      .toList();
  double sum(String t) => m
      .where((x) => x.type == t && !x.isRefund)
      .fold(0.0, (a, x) => a + x.amount);
  final refunds = m.where((x) => x.isRefund).fold(0.0, (a, x) => a + x.amount);
  return MonthSummary(
    sum('income'),
    math.max(0.0, sum('expense') - refunds),
    sum('saving'),
    sum('investment'),
  );
}

double categorySpent(
  List<TransactionModel> txs,
  String category, [
  YearMonth? month,
]) {
  final mo = month ?? YearMonth.now();
  return txs
      .where(
        (t) =>
            t.type == 'expense' &&
            !t.isTransfer &&
            YearMonth.from(t.date) == mo &&
            (t.category ?? '').toLowerCase() == category.toLowerCase(),
      )
      .fold(0.0, (a, t) => a + t.amount);
}

enum BudgetStatus {
  healthy('Sehat', '🟢'),
  watch('Waspadai', '🟡'),
  over('Lewat budget', '🔴');

  final String label;
  final String emoji;
  const BudgetStatus(this.label, this.emoji);
}

BudgetStatus budgetStatus(double spent, double limit) {
  if (spent > limit) return BudgetStatus.over;
  if (spent >= limit * 0.8) return BudgetStatus.watch;
  return BudgetStatus.healthy;
}

/// "Food spending lu 18% lebih tinggi dibanding bulan lalu."
String? budgetInsight(List<TransactionModel> txs, String category) {
  final now = categorySpent(txs, category);
  final last = categorySpent(txs, category, YearMonth.now().minusMonths(1));
  if (last <= 0 || now <= 0) return null;
  final diff = (now - last) / last * 100;
  if (diff >= 5)
    return '$category ${diff.round()}% lebih tinggi dibanding bulan lalu.';
  if (diff <= -5)
    return '$category ${(-diff).round()}% lebih hemat dibanding bulan lalu.';
  return '$category stabil dibanding bulan lalu.';
}

class NetWorth {
  final double assets;
  final double liabilities;
  final List<(String, double)> parts;
  const NetWorth(this.assets, this.liabilities, [this.parts = const []]);
  double get value => assets - liabilities;
}

/// Cash and bank money: opening balances (or the setup balance) + income − expense outside credit accounts.
double cashPosition(
  JourneyState s,
  List<TransactionModel> txs,
  List<WalletPocket> pockets,
) {
  final creditIds = pockets
      .where((p) => p.type.liability)
      .map((p) => p.id)
      .toSet();
  final ledger = txs
      .where((t) => !creditIds.contains(WalletStore.extractWalletId(t.note)))
      .fold(
        0.0,
        (a, t) =>
            a +
            (t.type == 'income'
                ? t.amount
                : (t.type == 'expense' ? -t.amount : 0.0)),
      );
  final accountOpening = pockets
      .where((p) => !p.type.liability)
      .fold(0.0, (a, p) => a + p.initialBalance);
  return (accountOpening > 0 ? accountOpening : s.profile.balance) + ledger;
}

/// Net worth = assets − liabilities.
/// Assets: account opening balances (or the setup balance when no account has one) + savings + investments
/// + everything recorded since. Liabilities: tracked debts + credit-card/paylater accounts.
/// Spending charged to a credit account raises that debt instead of lowering cash.
NetWorth netWorth(
  JourneyState s,
  List<TransactionModel> txs, [
  List<WalletPocket> pockets = const [],
]) {
  final p = s.profile;
  final cash = cashPosition(s, txs, pockets);
  var credit = 0.0;
  for (final pocket in pockets.where((p) => p.type.liability)) {
    final own = txs
        .where((t) => WalletStore.extractWalletId(t.note) == pocket.id)
        .toList();
    credit +=
        pocket.initialBalance +
        own
            .where((t) => t.type == 'expense')
            .fold(0.0, (a, t) => a + t.amount) -
        own.where((t) => t.type == 'income').fold(0.0, (a, t) => a + t.amount);
  }
  credit = math.max(0.0, credit);
  final assets = math.max(0.0, cash + p.savings + s.totalInvestments);
  final parts = <(String, double)>[
    ('Kas & rekening', math.max(0.0, cash)),
    ('Tabungan', p.savings),
    ('Investasi', s.totalInvestments),
    ('Utang', -s.totalDebt),
    ('Kartu kredit / PayLater', -credit),
  ].where((e) => e.$2 != 0.0).toList();
  return NetWorth(assets, s.totalDebt + credit, parts);
}

class FreedomPlan {
  final double target;
  final double current;
  final double monthlySaving;
  final int? months;
  const FreedomPlan(this.target, this.current, this.monthlySaving, this.months);

  double get progress => target <= 0 ? 0 : (current / target).clamp(0.0, 1.0);

  String get yearsLabel {
    if (target <= 0) return 'Lengkapi profil untuk menghitung';
    if (current >= target) return 'Sudah tercapai 🎉';
    final m = months;
    if (m == null) return 'Belum tercapai dengan pola saat ini';
    if (m < 12) return 'sekitar $m bulan lagi';
    final y = m / 12.0;
    return 'sekitar ${y < 10 ? y.toStringAsFixed(1) : y.round().toString()} tahun lagi';
  }
}

/// Freedom number = annual essential expenses ÷ safe withdrawal rate (4% ⇒ 25×).
/// Timeline compounds net worth monthly at the real return (return − inflation) plus monthly saving.
FreedomPlan freedomPlan(
  FreedomProfile profile,
  double current,
  double monthlyIncome,
  double monthlyExpense,
) {
  final annualEssential =
      math.max(0.0, profile.essentialExpense - profile.passiveIncome) * 12;
  final target = profile.withdrawalRate > 0
      ? annualEssential / (profile.withdrawalRate / 100)
      : 0.0;
  final saving = monthlyIncome - monthlyExpense;
  final realMonthly = ((profile.expectedReturn - profile.inflation) / 100) / 12;
  var nw = current;
  int? months;
  if (target > 0 && current < target) {
    for (var m = 1; m <= 12 * 80; m++) {
      nw = nw * (1 + realMonthly) + saving;
      if (nw >= target) {
        months = m;
        break;
      }
      if (saving <= 0 && realMonthly <= 0) break;
    }
  } else if (target > 0) {
    months = 0;
  }
  return FreedomPlan(target, current, saving, months);
}

class HealthScore {
  final int spending;
  final int saving;
  final int emergency;
  final int debt;
  final int investing;
  const HealthScore(
    this.spending,
    this.saving,
    this.emergency,
    this.debt,
    this.investing,
  );

  int get total =>
      (spending * 0.25 +
              saving * 0.25 +
              emergency * 0.2 +
              debt * 0.15 +
              investing * 0.15)
          .round();

  List<(String, int)> get parts => [
    ('Spending', spending),
    ('Saving', saving),
    ('Dana darurat', emergency),
    ('Utang', debt),
    ('Investasi', investing),
  ];
}

int _lin(double x, double x0, double x1, double y0, double y1) =>
    (y0 + (y1 - y0) * ((x - x0) / (x1 - x0)).clamp(0.0, 1.0)).round();

HealthScore healthScore(JourneyState s, MonthSummary month, NetWorth nw) {
  final profile = s.profile;
  final income = month.income > 0 ? month.income : profile.monthlyIncome;
  final expense = month.expense > 0 ? month.expense : profile.essentialExpense;
  final ratio = income > 0 ? expense / income : (expense > 0 ? 2.0 : 0.6);
  final spending = ratio <= 1
      ? _lin(ratio, 0.5, 1.0, 100.0, 40.0)
      : _lin(ratio, 1.0, 1.5, 40.0, 0.0);
  final rate = income > 0 ? (income - expense) / income * 100 : 0.0;
  final saving = rate < 0 ? 10 : _lin(rate, 0.0, 30.0, 30.0, 100.0);
  final essential = profile.essentialExpense > 0
      ? profile.essentialExpense
      : expense;
  final emergencyMonths = essential > 0 ? emergencySaved(s) / essential : 0.0;
  final emergency = _lin(emergencyMonths, 0.0, 6.0, 10.0, 100.0);
  final annualIncome = income * 12;
  final debt = s.totalDebt <= 0
      ? 100
      : _lin(
          annualIncome > 0 ? s.totalDebt / annualIncome : 2.0,
          0.0,
          1.0,
          90.0,
          20.0,
        );
  final invested = s.totalInvestments + month.investment;
  final investing = nw.assets <= 0
      ? 20
      : _lin(invested / nw.assets, 0.0, 0.3, 20.0, 100.0);
  return HealthScore(spending, saving, emergency, debt, investing);
}

/// Emergency money: savings typed at setup + everything put into an emergency-fund goal.
double emergencySaved(JourneyState s) =>
    s.profile.savings +
    s.goals
        .where((g) => g.name.toLowerCase().contains('darurat'))
        .fold(0.0, (a, g) => a + g.saved);

double emergencyTarget(FreedomProfile profile, [int months = 6]) =>
    profile.essentialExpense * months;

// ── Roadmap ─────────────────────────────────────────────────────────────────

class Phase {
  final int number;
  final String title;
  final String subtitle;
  final bool unlocked;
  final bool done;
  const Phase(this.number, this.title, this.subtitle, this.unlocked, this.done);
}

List<Phase> roadmap(
  List<TransactionModel> txs,
  JourneyState s,
  FreedomPlan plan,
) {
  final profile = s.profile;
  final budgets = s.budgets;
  final tracked = txs.map((t) => t.date).toSet().length >= 7;
  final controlled =
      budgets.isNotEmpty &&
      budgets.every((b) => categorySpent(txs, b.category) <= b.limit);
  final protectedFund =
      profile.essentialExpense > 0 &&
      emergencySaved(s) >= profile.essentialExpense * 3;
  final growing =
      s.totalInvestments > 0 || txs.any((t) => t.type == 'investment');
  final building = plan.target > 0 && plan.progress >= 0.25;
  final free =
      profile.essentialExpense > 0 &&
      profile.passiveIncome >= profile.essentialExpense;
  final done = [tracked, controlled, protectedFund, growing, building, free];
  const info = [
    ('Know Your Money', 'Catat pemasukan & pengeluaran (7 hari)'),
    ('Control Your Money', 'Punya budget & tetap di bawah batas'),
    ('Protect Your Money', 'Dana darurat ≥ 3 bulan kebutuhan'),
    ('Grow Your Money', 'Mulai berinvestasi'),
    ('Build Wealth', 'Net worth ≥ 25% target freedom'),
    ('Financial Freedom', 'Passive income ≥ kebutuhan pokok'),
  ];
  // A phase unlocks once every earlier phase is done.
  return [
    for (var i = 0; i < info.length; i++)
      Phase(
        i + 1,
        info[i].$1,
        info[i].$2,
        i == 0 || done.take(i).every((e) => e),
        done[i],
      ),
  ];
}

// ── Streak ──────────────────────────────────────────────────────────────────

class Streak {
  final int days;
  final bool shieldAvailable;
  final bool atRisk;
  const Streak(this.days, this.shieldAvailable, this.atRisk);
}

/// Days counted by tracking or check-in. A streak shield forgives one missed day per calendar month,
/// so a single slip never wipes the streak.
Streak streak(List<TransactionModel> txs, JourneyState s, [DateTime? today]) {
  final t = today ?? Dates.today();
  final active = <DateTime>{...txs.map((e) => e.date), ...s.checkIns};
  var day = active.contains(t) ? t : Dates.addDays(t, -1);
  var count = 0;
  final shieldMonths = <YearMonth>{};
  while (count < 3650) {
    final month = YearMonth.from(day);
    if (active.contains(day)) {
      count++;
    } else if (count > 0 &&
        !shieldMonths.contains(month) &&
        active.contains(Dates.addDays(day, -1))) {
      shieldMonths.add(month);
    } else {
      break;
    }
    day = Dates.addDays(day, -1);
  }
  return Streak(
    count,
    !shieldMonths.contains(YearMonth.from(t)),
    !active.contains(t),
  );
}

// ── Quests ──────────────────────────────────────────────────────────────────

class Quest {
  final String key;
  final String title;
  final int xp;
  final bool done;
  final bool weekly;
  const Quest(this.key, this.title, this.xp, this.done, {this.weekly = false});
}

bool _isClaimedToday(JourneyState s, String prefix) =>
    s.claimed.contains('$prefix:${Dates.iso(Dates.today())}');

/// Quests reward meaningful, accurate record keeping — never creating transactions or merely opening
/// the app. A day counts as covered when it has records or the user confirmed "nothing to record".
List<Quest> quests(
  List<TransactionModel> txs,
  JourneyState s, [
  DateTime? today,
]) {
  final t = today ?? Dates.today();
  final recorded = txs.map((e) => e.date).toSet();
  bool covered(DateTime d) => recorded.contains(d) || s.checkIns.contains(d);
  final last7 = [for (var i = 1; i <= 7; i++) Dates.addDays(t, -i)];
  final gaps = last7.where((d) => !covered(d)).length;
  Budget? food;
  for (final b in s.budgets) {
    final c = b.category.toLowerCase();
    if (food == null && (c.contains('makan') || c.contains('food'))) food = b;
  }
  final savedToday = _isClaimedToday(s, 'save');
  final weekStart = Dates.addDays(t, -(t.weekday - 1));
  var weekCovered = 0;
  for (var d = weekStart; !d.isAfter(t); d = Dates.addDays(d, 1)) {
    if (covered(d)) weekCovered++;
  }
  final week = Dates.iso(weekStart);
  final today0 = Dates.iso(t);
  return [
    Quest(
      'daily:$today0:checkin',
      'Konfirmasi catatan hari ini lengkap',
      Xp.checkIn,
      s.checkIns.contains(t),
    ),
    Quest(
      'daily:$today0:complete7',
      gaps == 0
          ? 'Catatan 7 hari terakhir lengkap'
          : 'Lengkapi catatan 7 hari terakhir ($gaps hari belum dicek)',
      Xp.trackDay,
      gaps == 0,
    ),
    if (food != null)
      Quest(
        'daily:$today0:food',
        'Tetap di bawah budget ${food.category}',
        Xp.budgetDay,
        categorySpent(txs, food.category) <= food.limit,
      ),
    if (s.goals.any((g) => !g.done))
      Quest(
        'daily:$today0:save',
        'Setor ke tujuan tabungan',
        Xp.save,
        savedToday,
      ),
    Quest(
      'weekly:$week:record5',
      '5 hari minggu ini tercatat lengkap ($weekCovered/5)',
      Xp.weekly,
      weekCovered >= 5,
      weekly: true,
    ),
    Quest(
      'weekly:$week:summary',
      'Tinjau ringkasan minggu ini',
      40,
      s.claimed.contains('weekly:$week:summary'),
      weekly: true,
    ),
  ];
}

// ── Achievements ────────────────────────────────────────────────────────────

class Achievement {
  final String id;
  final String emoji;
  final String title;
  final String description;
  final int xp;
  final bool unlocked;
  const Achievement(
    this.id,
    this.emoji,
    this.title,
    this.description,
    this.xp,
    this.unlocked,
  );
}

List<Achievement> achievements(
  List<TransactionModel> txs,
  JourneyState s,
  NetWorth nw,
  int streakDays,
) {
  final p = s.profile;
  final lastMonth = YearMonth.now().minusMonths(1);
  return [
    Achievement(
      'first_step',
      '👣',
      'Langkah Pertama',
      'Catat transaksi pertama',
      20,
      txs.isNotEmpty,
    ),
    Achievement(
      'streak7',
      '🔥',
      'Streak 7 Hari',
      'Catat keuangan 7 hari beruntun',
      70,
      streakDays >= 7,
    ),
    Achievement(
      'budget_master',
      '🎯',
      'Ahli Budget',
      'Semua budget aman sebulan penuh',
      150,
      s.budgets.isNotEmpty &&
          s.budgets.every((b) {
            final v = categorySpent(txs, b.category, lastMonth);
            return v >= 0.01 && v <= b.limit;
          }),
    ),
    Achievement(
      'first_million',
      '💰',
      'Juta Pertama',
      'Net worth mencapai Rp1 juta',
      50,
      nw.value >= 1000000,
    ),
    Achievement(
      'emergency_ready',
      '🛡️',
      'Siap Darurat',
      'Dana darurat 3 bulan kebutuhan',
      200,
      p.essentialExpense > 0 && emergencySaved(s) >= p.essentialExpense * 3,
    ),
    Achievement(
      'investor',
      '📈',
      'Investor',
      'Catat investasi pertama',
      50,
      s.totalInvestments > 0 || txs.any((t) => t.type == 'investment'),
    ),
    Achievement(
      'debt_free',
      '🕊️',
      'Bebas Utang',
      'Semua utang tercatat lunas',
      250,
      s.debts.isNotEmpty && s.debts.every((d) => d.paidOff),
    ),
    Achievement(
      'goal_hit',
      '🏁',
      'Tujuan Tercapai',
      'Capai satu tujuan keuangan',
      100,
      s.goals.any((g) => g.done),
    ),
    Achievement(
      'wealth_builder',
      '🏗️',
      'Pembangun Aset',
      'Net worth mencapai Rp100 juta',
      300,
      nw.value >= 100000000,
    ),
    Achievement(
      'freedom',
      '👑',
      'Bebas Finansial',
      'Passive income menutup kebutuhan pokok',
      1000,
      p.essentialExpense > 0 && p.passiveIncome >= p.essentialExpense,
    ),
  ];
}

/// Unlocks newly earned achievements once (XP + server achievement row).
Future<void> syncAchievements(List<Achievement> list) async {
  final user = AuthStore.current.userId;
  if (user == null) return;
  var celebrated = false;
  for (final a in list.where((a) => a.unlocked)) {
    final key = 'ach:${a.id}';
    if (JourneyStore.isClaimed(key)) continue;
    if (await JourneyStore.claim(key, a.xp)) {
      try {
        await UserStatsService.unlockAchievement(
          user,
          a.title,
          a.description,
          a.xp,
        );
      } catch (_) {}
      if (!celebrated) {
        Overlays.achievement(a.title, a.description, a.xp);
        celebrated = true;
      }
    }
  }
}

// ── Recurring transactions ─────────────────────────────────────────────────

/// Records every due occurrence of the user's recurring rules; returns how many were created.
Future<int> runRecurring(String userId) async {
  JourneyStore.ensureLoaded();
  var created = 0;
  for (final rule in JourneyStore.current.recurring) {
    for (final day in rule.dueDates()) {
      final note = WalletStore.encodeNote(
        [if (rule.note != null) rule.note!, '🔁 Berulang'].join(' · '),
        rule.walletId,
      );
      try {
        final tx = TransactionComposer.compose(
          userId: userId,
          type: rule.type,
          amount: rule.amount,
          date: day,
          category: rule.category,
          note: note,
        );
        await TransactionComposer.persist(tx);
        JourneyStore.markRecurringRun(rule.id, day);
        created++;
      } catch (_) {}
    }
  }
  return created;
}
