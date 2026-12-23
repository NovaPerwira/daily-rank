import 'dart:convert';
import 'dart:math' as math;

import '../../core/model/models.dart';
import '../../core/services/prefs.dart';
import '../../core/services/supa.dart';
import '../../core/util/format.dart';
import '../../core/util/json.dart';
import '../../core/util/year_month.dart';
import 'journey.dart';
import 'journey_data.dart';

// ── Category comparisons ────────────────────────────────────────────────────

class CategoryChange {
  final String category;
  final double now;
  final double before;
  const CategoryChange(this.category, this.now, this.before);

  double get diff => now - before;
  double? get pct => before > 0 ? diff / before * 100 : null;
}

Map<String, double> categoryTotals(
  List<TransactionModel> txs,
  YearMonth month, [
  int? untilDay,
]) {
  final out = <String, double>{};
  for (final t in txs) {
    if (t.type == 'expense' &&
        !t.isTransfer &&
        YearMonth.from(t.date) == month &&
        (untilDay == null || t.date.day <= untilDay)) {
      final c = t.category ?? 'Lainnya';
      out[c] = (out[c] ?? 0) + t.amount;
    }
  }
  return out;
}

/// Expense change per category between two months. With [samePeriod] the earlier month is cut at today's
/// day-of-month, so "this month so far" is compared fairly with the same days of last month.
List<CategoryChange> categoryChanges(
  List<TransactionModel> txs,
  YearMonth month, {
  required bool samePeriod,
}) {
  final prev = month.minusMonths(1);
  final day = samePeriod ? Dates.today().day : null;
  final now = categoryTotals(txs, month, day);
  final before = categoryTotals(txs, prev, day);
  final keys = {...now.keys, ...before.keys};
  final out = [
    for (final k in keys) CategoryChange(k, now[k] ?? 0.0, before[k] ?? 0.0),
  ];
  out.sort((a, b) => b.diff.compareTo(a.diff));
  return out;
}

const _essentialWords = [
  'tagihan',
  'bill',
  'sewa',
  'kos',
  'listrik',
  'air',
  'cicilan',
  'pendidikan',
  'kesehatan',
  'dana darurat', //
  'investasi',
  'asuransi',
  'makan',
  'transport',
  'bensin',
  'bbm',
  'pulsa',
  'internet',
];

bool isEssential(String category) {
  final c = category.toLowerCase();
  return _essentialWords.any(c.contains);
}

// ── Monthly review ──────────────────────────────────────────────────────────

class MonthlyReview {
  final YearMonth month;
  final MonthSummary summary;
  final MonthSummary previous;

  /// Change between month-end net worth snapshots; null when either snapshot is missing.
  final double? netWorthChange;
  final int? healthChange;
  final List<String> wins;
  final List<String> problems;
  final List<String> nextGoals;
  const MonthlyReview(
    this.month,
    this.summary,
    this.previous,
    this.netWorthChange,
    this.healthChange,
    this.wins,
    this.problems,
    this.nextGoals,
  );
}

String _pctText(double now, double before) =>
    before == 0.0 ? '' : '${((now - before) / before * 100).abs().round()}%';

MonthlyReview monthlyReview(
  List<TransactionModel> txs,
  JourneyState s,
  YearMonth month,
) {
  final sum = monthSummary(txs, month);
  final prev = monthSummary(txs, month.minusMonths(1));
  final changes = categoryChanges(txs, month, samePeriod: false);
  final wins = <String>[];
  final problems = <String>[];

  if (prev.saved != 0.0 && sum.saved > prev.saved) {
    wins.add(
      'Tabungan naik ${_pctText(sum.saved, prev.saved)} dibanding bulan sebelumnya',
    );
  } else if (sum.saved > 0) {
    wins.add('Kamu menyisakan ${formatIdrCompact(sum.saved)} bulan ini');
  }
  for (final c
      in changes.where((c) => (c.pct ?? 0.0) <= -8 && c.before > 0).take(2)) {
    wins.add('${c.category} turun ${c.pct!.abs().round()}%');
  }
  final doneGoals = s.goals.where((g) => g.done).length;
  if (doneGoals > 0) wins.add('$doneGoals goal tercapai 🏁');
  if (sum.investment > 0)
    wins.add('Berinvestasi ${formatIdrCompact(sum.investment)}');

  if (sum.saved < 0)
    problems.add(
      'Pengeluaran melebihi pemasukan sebesar ${formatIdrCompact(-sum.saved)}',
    );
  for (final c
      in changes
          .where(
            (c) =>
                (c.pct ?? 0.0) >= 15 &&
                c.diff >= 50000 &&
                !isEssential(c.category),
          )
          .take(2)) {
    problems.add(
      '${c.category} naik ${c.pct!.round()}% (+${formatIdrCompact(c.diff)})',
    );
  }
  for (final b in s.budgets) {
    final spent = categorySpent(txs, b.category, month);
    if (spent > b.limit)
      problems.add(
        'Budget ${b.category} terlewati ${formatIdrCompact(spent - b.limit)}',
      );
  }

  final next = <String>[];
  final saveTarget = math.max(sum.saved * 1.1, sum.income * 0.1);
  if (saveTarget > 0)
    next.add(
      'Sisihkan ${formatIdrCompact((saveTarget / 50000).round() * 50000.0)}',
    );
  for (final c in changes) {
    if (c.diff > 0 && !isEssential(c.category)) {
      next.add(
        'Kurangi ${c.category} 10% (≈ ${formatIdrCompact(c.now * 0.1)})',
      );
      break;
    }
  }
  if (s.budgets.isEmpty) next.add('Buat 1 budget untuk kategori terbesarmu');
  if (next.isEmpty)
    next.add('Catat transaksi setiap hari untuk insight yang lebih akurat');

  final healthNow = s.healthHistory[month.toString()];
  final healthBefore = s.healthHistory[month.minusMonths(1).toString()];
  final nwNow = s.netWorthHistory[month.toString()];
  final nwBefore = s.netWorthHistory[month.minusMonths(1).toString()];
  return MonthlyReview(
    month,
    sum,
    prev,
    (nwNow != null && nwBefore != null) ? nwNow - nwBefore : null,
    (healthNow != null && healthBefore != null)
        ? healthNow - healthBefore
        : null,
    wins.isEmpty
        ? ['Kamu tetap mencatat — itu langkah pertama yang paling penting']
        : wins,
    problems,
    next,
  );
}

/// The review for last month is ready during the first week of a month until it's been claimed.
YearMonth? pendingReviewMonth(
  JourneyState s,
  List<TransactionModel> txs, [
  DateTime? today,
]) {
  final t = today ?? Dates.today();
  final last = YearMonth.from(t).minusMonths(1);
  if (t.day > 10) return null;
  if (!txs.any((x) => YearMonth.from(x.date) == last)) return null;
  return s.claimed.contains('review:$last') ? null : last;
}

// ── AI coach (deterministic part) ──────────────────────────────────────────

/// "Kenapa bulan ini gue boros?" answered from real data.
String explainSpending(List<TransactionModel> txs) {
  final month = YearMonth.now();
  final day = Dates.today().day;
  final nowTotal = txs
      .where(
        (t) =>
            t.type == 'expense' &&
            !t.isTransfer &&
            YearMonth.from(t.date) == month,
      )
      .fold(0.0, (a, t) => a + t.amount);
  final beforeTotal = txs
      .where(
        (t) =>
            t.type == 'expense' &&
            !t.isTransfer &&
            YearMonth.from(t.date) == month.minusMonths(1) &&
            t.date.day <= day,
      )
      .fold(0.0, (a, t) => a + t.amount);
  if (nowTotal == 0.0)
    return 'Belum ada pengeluaran tercatat bulan ini, jadi belum ada pola yang bisa dianalisis.';
  if (beforeTotal == 0.0)
    return 'Pengeluaran bulan ini ${formatIdrCompact(nowTotal)}. Belum ada data bulan lalu di periode yang sama untuk dibandingkan.';
  final pct = (nowTotal - beforeTotal) / beforeTotal * 100;
  final up = categoryChanges(
    txs,
    month,
    samePeriod: true,
  ).where((c) => c.diff > 0).take(2).toList();
  final head = pct >= 0
      ? 'Pengeluaran kamu naik ${pct.round()}% dibanding periode yang sama bulan lalu (${formatIdrCompact(nowTotal)} vs ${formatIdrCompact(beforeTotal)}).'
      : 'Pengeluaran kamu justru turun ${(-pct).round()}% dibanding periode yang sama bulan lalu. Nice!';
  if (up.isEmpty) return head;
  return '$head Kontributor terbesar: ${up.map((c) => '${c.category} (+${formatIdrCompact(c.diff)})').join(' dan ')}.';
}

/// "Gimana supaya gue bisa nabung lebih banyak?" from the last 3 complete months.
String saveMorePlan(List<TransactionModel> txs) {
  final months = [
    for (var i = 1; i <= 3; i++) YearMonth.now().minusMonths(i),
  ].where((m) => txs.any((t) => YearMonth.from(t.date) == m)).toList();
  if (months.isEmpty)
    return 'Butuh minimal satu bulan penuh data untuk menghitung potensi tabungan. Terus catat ya!';
  final sums = months.map((m) => monthSummary(txs, m)).toList();
  final income = sums.fold(0.0, (a, s) => a + s.income) / months.length;
  final expense = sums.fold(0.0, (a, s) => a + s.expense) / months.length;
  if (income <= 0)
    return 'Catat pemasukanmu juga, supaya saving rate bisa dihitung.';
  var discretionary = 0.0;
  for (final m in months) {
    categoryTotals(txs, m).forEach((k, v) {
      if (!isEssential(k)) discretionary += v;
    });
  }
  discretionary /= months.length;
  final cut = (discretionary * 0.2 / 50000).round() * 50000.0;
  final rate = (income - expense) / income * 100;
  final newRate = (income - expense + cut) / income * 100;
  if (cut <= 0) {
    return 'Saving rate rata-rata kamu ${rate.round()}%. Pengeluaran non-esensial sudah kecil — fokus berikutnya bisa ke menambah pemasukan.';
  }
  return 'Berdasarkan ${months.length} bulan terakhir, saving rate kamu sekitar ${rate.round()}%. '
      'Kalau pengeluaran non-esensial dikurangi sekitar ${formatIdrCompact(cut)}/bulan, saving rate bisa naik ke sekitar ${newRate.round()}%.';
}

/// Compact data summary sent to the LLM — totals only, no notes or account identifiers.
String coachContext(JourneyData d) {
  final months = [for (var i = 0; i <= 3; i++) YearMonth.now().minusMonths(i)];
  return jsonEncode({
    'today': Dates.iso(Dates.today()),
    'months': [
      for (final m in months)
        () {
          final s = monthSummary(d.txs, m);
          return {
            'month': m.toString(),
            'income': s.income.round(),
            'expense': s.expense.round(),
            'saving': s.saving.round(),
            'investment': s.investment.round(),
            'expenseByCategory': categoryTotals(
              d.txs,
              m,
            ).map((k, v) => MapEntry(k, v.round())),
          };
        }(),
    ],
    'budgets': [
      for (final b in d.state.budgets)
        {
          'category': b.category,
          'limit': b.limit.round(),
          'spent': categorySpent(d.txs, b.category).round(),
        },
    ],
    'goals': [
      for (final g in d.state.goals)
        {'name': g.name, 'target': g.target.round(), 'saved': g.saved.round()},
    ],
    'debts': [
      for (final x in d.state.debts)
        {
          'name': x.name,
          'remaining': x.remaining.round(),
          'interest': x.interest,
          'monthlyPayment': x.monthlyPayment.round(),
        },
    ],
    'essentialExpense': d.state.profile.essentialExpense.round(),
    'emergencySavings': emergencySaved(d.state).round(),
    'netWorth': d.netWorthValue.value.round(),
    'healthScore': d.health.total,
    'freedomTarget': d.plan.target.round(),
  });
}

// ── Notifications ──────────────────────────────────────────────────────────

/// Facts saved whenever the app computes the journey, read by the daily reminder (no network there).
class JourneyNotifications {
  JourneyNotifications._();
  static const _keyPrefix = 'journey_notification_facts_v1';

  /// Facts are per account so a different user never sees the previous user's reminders; no session → no facts.
  static String? _key() {
    try {
      final id = Supa.client.auth.currentUser?.id;
      return id == null ? null : '${_keyPrefix}_$id';
    } catch (_) {
      return null;
    }
  }

  static void save(JourneyData d) {
    Goal? goal;
    for (final g in d.state.goals.where((g) => !g.done && g.target > 0)) {
      if (goal == null || (g.target - g.saved) < (goal.target - goal.saved))
        goal = g;
    }
    Budget? over;
    for (final b in d.state.budgets) {
      if (over == null && categorySpent(d.txs, b.category) > b.limit) over = b;
    }
    CategoryChange? topUp;
    for (final c in categoryChanges(d.txs, YearMonth.now(), samePeriod: true)) {
      if ((c.pct ?? 0.0) >= 15 && c.diff >= 50000 && !isEssential(c.category)) {
        topUp = c;
        break;
      }
    }
    DateTime? lastActive;
    for (final t in d.txs) {
      if (lastActive == null || t.date.isAfter(lastActive)) lastActive = t.date;
    }
    DateTime? lastCheckIn;
    for (final c in d.state.checkIns) {
      if (lastCheckIn == null || c.isAfter(lastCheckIn)) lastCheckIn = c;
    }
    final facts = jsonEncode({
      'date': Dates.iso(Dates.today()),
      'streak': d.streakInfo.days,
      'lastActive': lastActive == null
          ? '-999999999-01-01'
          : Dates.iso(lastActive),
      'checkIns': lastCheckIn == null ? null : Dates.iso(lastCheckIn),
      'goal': goal == null
          ? null
          : '🎯 Tinggal ${formatIdrCompact(goal.target - goal.saved)} lagi menuju goal ${goal.name}.',
      'budget': over == null
          ? null
          : '⚠️ Budget ${over.category} sudah terlewati bulan ini.',
      'trend': topUp == null
          ? null
          : '⚠️ ${topUp.category} ${topUp.pct!.round()}% di atas periode yang sama bulan lalu.',
    });
    final k = _key();
    if (k != null) Prefs.setString(k, facts);
  }

  /// One meaningful message per day, most urgent first; null falls back to the plain reminder.
  static (String, String)? message([DateTime? today]) {
    try {
      final k = _key();
      if (k == null) return null;
      final raw = Prefs.getString(k);
      if (raw == null) return null;
      final o = decodeJsonObject(raw);
      if (o == null) return null;
      String? str(String key) {
        final v = o.str(key);
        return (v == null || v == 'null') ? null : v;
      }

      final t = Dates.iso(today ?? Dates.today());
      final streakDays = int.tryParse(str('streak') ?? '') ?? 0;
      final activeToday = str('lastActive') == t || str('checkIns') == t;
      if (streakDays >= 3 && !activeToday) {
        return (
          '🔥 Streak $streakDays hari-mu terancam',
          'Catat satu transaksi atau check-in supaya streak tetap jalan.',
        );
      }
      if (str('budget') != null) return ('Cek budget kamu', str('budget')!);
      if (str('goal') != null) return ('Tujuan makin dekat', str('goal')!);
      if (str('trend') != null)
        return ('Pola pengeluaran berubah', str('trend')!);
      return null;
    } catch (_) {
      return null;
    }
  }
}

// ── Advanced insights (P2) ─────────────────────────────────────────────────

/// A proactive insight; [subscription] carries a detected repeating payment that can become a recurring rule.
class Insight {
  final String id;
  final String emoji;
  final String title;
  final String body;
  final bool positive;
  final DetectedSubscription? subscription;
  const Insight(
    this.id,
    this.emoji,
    this.title,
    this.body, {
    this.positive = false,
    this.subscription,
  });
}

class DetectedSubscription {
  final String category;
  final double amount;
  final int dayOfMonth;
  final String? note;
  const DetectedSubscription(
    this.category,
    this.amount,
    this.dayOfMonth,
    this.note,
  );
}

List<TransactionModel> _expenses(List<TransactionModel> txs) =>
    txs.where((t) => t.type == 'expense' && !t.isTransfer).toList();

/// Month-end projection from the current daily pace.
double projectedMonthExpense(List<TransactionModel> txs, [DateTime? today]) {
  final t = today ?? Dates.today();
  final month = YearMonth.from(t);
  final spent = _expenses(txs)
      .where((x) => YearMonth.from(x.date) == month)
      .fold(0.0, (a, x) => a + x.amount);
  return spent / t.day * month.lengthOfMonth;
}

/// Same category, amount within ±5%, in each of the last [months] months → probably a subscription/bill.
List<DetectedSubscription> detectSubscriptions(
  List<TransactionModel> txs,
  List<RecurringRule> rules, {
  DateTime? today,
  int months = 2,
}) {
  final t = today ?? Dates.today();
  final recent = [
    for (var i = 1; i <= months; i++) YearMonth.from(t).minusMonths(i - 1),
  ];
  final byCat = <String, List<TransactionModel>>{};
  for (final x in _expenses(
    txs,
  ).where((x) => recent.contains(YearMonth.from(x.date)))) {
    byCat.putIfAbsent(x.category ?? '', () => []).add(x);
  }
  final out = <DetectedSubscription>[];
  byCat.forEach((cat, list) {
    if (list.isEmpty) return;
    var anchor = list.first;
    for (final x in list) {
      if (x.date.isAfter(anchor.date)) anchor = x;
    }
    final matches = [
      for (final m in recent)
        list
            .where(
              (x) =>
                  YearMonth.from(x.date) == m &&
                  (x.amount - anchor.amount).abs() <= anchor.amount * 0.05,
            )
            .firstOrNull,
    ];
    if (matches.any((e) => e == null) || anchor.amount < 10000) return;
    if (rules.any(
      (r) =>
          r.category.toLowerCase() == cat.toLowerCase() &&
          (r.amount - anchor.amount).abs() <= anchor.amount * 0.05,
    ))
      return;
    final note = anchor.note?.replaceFirst(
      RegExp(r'^\[\[wallet:[^\]]+\]\]'),
      '',
    );
    out.add(
      DetectedSubscription(
        cat,
        anchor.amount,
        anchor.date.day,
        (note == null || note.trim().isEmpty) ? null : note,
      ),
    );
  });
  return out;
}

List<Insight> smartInsights(JourneyData d, [DateTime? today]) {
  final t = today ?? Dates.today();
  final out = <Insight>[];
  final month = YearMonth.from(t);
  final txs = d.txs;

  // 1. Month-end pace
  if (t.day >= 5) {
    final projected = projectedMonthExpense(txs, t);
    final last = monthSummary(txs, month.minusMonths(1)).expense;
    final income = d.month.income > 0
        ? d.month.income
        : d.state.profile.monthlyIncome;
    if (income > 0 && projected > income) {
      out.add(
        Insight(
          'pace',
          '📉',
          'Laju pengeluaran melebihi pemasukan',
          'Dengan laju sekarang, pengeluaran bulan ini diproyeksikan ${formatIdrCompact(projected)} — di atas pemasukan ${formatIdrCompact(income)}.',
        ),
      );
    } else if (last > 0 && projected > last * 1.15) {
      out.add(
        Insight(
          'pace',
          '📈',
          'Bulan ini lebih boros',
          'Proyeksi akhir bulan ${formatIdrCompact(projected)}, ${((projected - last) / last * 100).round()}% di atas bulan lalu.',
        ),
      );
    } else if (last > 0 && projected < last * 0.9) {
      out.add(
        Insight(
          'pace',
          '🌱',
          'Lebih hemat dari bulan lalu',
          'Proyeksi akhir bulan ${formatIdrCompact(projected)}, ${((last - projected) / last * 100).round()}% lebih rendah. Pertahankan!',
          positive: true,
        ),
      );
    }
  }

  // 2. Budget burn-rate: when will the budget run out?
  for (final b in d.state.budgets) {
    final spent = categorySpent(txs, b.category, month);
    if (spent >= 0.01 && spent <= b.limit && t.day >= 3) {
      final perDay = spent / t.day;
      final runsOut = (b.limit / perDay).toInt();
      if (runsOut < month.lengthOfMonth) {
        out.add(
          Insight(
            'burn:${b.category}',
            '⏳',
            'Budget ${b.category} bisa habis tanggal $runsOut',
            'Terpakai ${formatIdrCompact(spent)} dari ${formatIdrCompact(b.limit)}. Kurangi sedikit per hari supaya cukup sampai akhir bulan.',
          ),
        );
      }
    }
  }

  // 3. Unusual transaction in the last 7 days (> 3× the category median)
  final all = _expenses(txs);
  final byCat = <String, List<TransactionModel>>{};
  for (final x in all) {
    byCat.putIfAbsent(x.category ?? '', () => []).add(x);
  }
  final recent =
      all.where((x) => !x.date.isBefore(Dates.addDays(t, -7))).toList()
        ..sort((a, b) => b.amount.compareTo(a.amount));
  for (final tx in recent) {
    final hist =
        (byCat[tx.category ?? ''] ?? const <TransactionModel>[])
            .where((x) => !identical(x, tx))
            .map((x) => x.amount)
            .toList()
          ..sort();
    if (hist.length >= 3 && tx.amount > 3 * hist[hist.length ~/ 2]) {
      out.add(
        Insight(
          'unusual:${tx.id}',
          '🔎',
          'Transaksi tidak biasa',
          '${tx.category} ${formatIdrCompact(tx.amount)} pada ${tx.date.day}/${tx.date.month} jauh di atas kebiasaanmu. Pastikan memang disengaja.',
        ),
      );
      break;
    }
  }

  // 4. Subscriptions not yet set as recurring
  for (final s in detectSubscriptions(
    txs,
    d.state.recurring,
    today: t,
  ).take(2)) {
    out.add(
      Insight(
        'sub:${s.category}',
        '🔁',
        'Sepertinya pembayaran rutin',
        '${s.category} ${formatIdrCompact(s.amount)} muncul tiap bulan. Jadikan transaksi berulang supaya tercatat otomatis?',
        subscription: s,
      ),
    );
  }

  // 5. Weekend share of discretionary spending
  final disc = _expenses(txs)
      .where(
        (x) =>
            YearMonth.from(x.date) == month && !isEssential(x.category ?? ''),
      )
      .toList();
  final total = disc.fold(0.0, (a, x) => a + x.amount);
  final weekend = disc
      .where(
        (x) =>
            x.date.weekday == DateTime.saturday ||
            x.date.weekday == DateTime.sunday,
      )
      .fold(0.0, (a, x) => a + x.amount);
  if (total > 300000 && weekend / total > 0.5) {
    out.add(
      Insight(
        'weekend',
        '🗓️',
        'Weekend jadi titik boros',
        '${(weekend / total * 100).round()}% pengeluaran non-esensial bulan ini terjadi di akhir pekan.',
      ),
    );
  }

  // 6. Saving-rate improvement
  final prevRate = d.lastMonth.savingRate;
  final rate = d.month.savingRate;
  if (prevRate != null && rate != null && rate - prevRate >= 5) {
    out.add(
      Insight(
        'rate',
        '🏅',
        'Saving rate naik',
        'Saving rate ${prevRate.round()}% → ${rate.round()}% dibanding bulan lalu.',
        positive: true,
      ),
    );
  }
  return out;
}

// ── Advanced simulation (P2) ───────────────────────────────────────────────

class ProjectionPoint {
  final int year;
  final double value;
  const ProjectionPoint(this.year, this.value);
}

/// Yearly real net worth over [years] with monthly compounding at (return − inflation) plus monthly saving.
List<ProjectionPoint> project(
  double start,
  double monthlySaving,
  double annualReturn,
  double inflation,
  int years, {
  double lumpSum = 0.0,
}) {
  final r = (annualReturn - inflation) / 100 / 12;
  var nw = start + lumpSum;
  final out = <ProjectionPoint>[ProjectionPoint(0, nw)];
  for (var y = 1; y <= years; y++) {
    for (var m = 0; m < 12; m++) {
      nw = nw * (1 + r) + monthlySaving;
    }
    out.add(ProjectionPoint(y, nw));
  }
  return out;
}

/// First year a projection reaches [target], or null.
int? yearReached(List<ProjectionPoint> points, double target) {
  for (final p in points) {
    if (p.value >= target && target > 0) return p.year;
  }
  return null;
}

// ── Automation (P2) ────────────────────────────────────────────────────────

/// Learns "words in the note → category" from the user's own history for auto-categorisation.
class CategoryLearner {
  CategoryLearner._();
  static Map<String, String> _model = {};

  static List<String> _words(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'\[\[wallet:[^\]]+\]\]'), '')
      .split(RegExp(r'[^a-z0-9]+'))
      .where((w) => w.length >= 3 && int.tryParse(w) == null)
      .toList();

  static void learn(List<TransactionModel> txs) {
    final votes = <String, Map<String, int>>{};
    for (final tx in txs) {
      if (tx.isTransfer ||
          (tx.note?.trim().isEmpty ?? true) ||
          (tx.category?.trim().isEmpty ?? true))
        continue;
      for (final w in _words(tx.note!)) {
        final m = votes.putIfAbsent(w, () => {});
        m[tx.category!] = (m[tx.category!] ?? 0) + 1;
      }
    }
    // Keep words that clearly point to one category.
    final model = <String, String>{};
    votes.forEach((w, cats) {
      var bestKey = '';
      var best = -1;
      cats.forEach((k, v) {
        if (v > best) {
          best = v;
          bestKey = k;
        }
      });
      final sum = cats.values.fold(0, (a, b) => a + b);
      if (best >= 2 && best >= sum * 0.75) model[w] = bestKey;
    });
    _model = model;
  }

  static void reset() => _model = {};

  static String? suggest(String text) {
    final counts = <String, int>{};
    for (final w in _words(text)) {
      final c = _model[w];
      if (c != null) counts[c] = (counts[c] ?? 0) + 1;
    }
    String? best;
    var n = 0;
    counts.forEach((k, v) {
      if (v > n) {
        n = v;
        best = k;
      }
    });
    return best;
  }
}

/// Auto-save: share of each recorded income moved to a goal.
class AutoSaveRule {
  final String goalId;
  final int percent;
  const AutoSaveRule(this.goalId, this.percent);
}
