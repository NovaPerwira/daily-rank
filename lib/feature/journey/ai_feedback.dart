import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/services/ai_services.dart';
import '../../core/services/prefs.dart';
import '../../core/util/format.dart';
import '../../core/util/json.dart';
import '../../core/util/year_month.dart';
import '../character/character.dart';
import '../onboarding/assessment.dart';
import 'insights.dart';
import 'journey.dart';
import 'journey_data.dart';

/// One prioritised step with its expected effect.
class FeedbackAction {
  final String title;
  final String detail;
  final String impact;
  const FeedbackAction(this.title, this.detail, this.impact);
}

/// Personal, data-grounded feedback written in the guide's voice.
class AiFeedback {
  final DateTime date;
  final String headline;
  final String summary;
  final List<String> strengths;
  final List<String> risks;
  final List<FeedbackAction> actions;
  final String focus;
  final String encouragement;
  final bool fromAi;

  /// Fingerprint of the data used, so the UI can tell when it is stale.
  final String dataKey;

  const AiFeedback(
    this.date,
    this.headline,
    this.summary,
    this.strengths,
    this.risks,
    this.actions,
    this.focus,
    this.encouragement,
    this.fromAi,
    this.dataKey,
  );
}

/// AI feedback engine: builds a rich, per-user context (persona, goals, dream, risk tier, health parts,
/// budgets, debts, trends and what earlier advice the user acted on), asks the LLM for structured JSON,
/// and falls back to a deterministic analysis when AI is unavailable.
class AiFeedbackStore extends ChangeNotifier {
  AiFeedbackStore._();
  static final AiFeedbackStore instance = AiFeedbackStore._();

  AiFeedback? current;
  bool loading = false;
  String? _loadedFor;

  static String _key(String base) => '$base:${AccountScope.user ?? 'guest'}';

  void ensureLoaded() {
    final owner = AccountScope.user ?? 'guest';
    if (_loadedFor == owner) return;
    _loadedFor = owner;
    current = _decode(Prefs.getString(_key('ai_feedback_v1')));
    notifyListeners();
  }

  /// Titles of past actions + whether the user marked them done — the feedback "memory".
  List<(String, bool)> _history() =>
      (Prefs.getStringList(_key('ai_feedback_history_v1')) ?? const <String>[])
          .map((e) => (e.substring(e.indexOf('|') + 1), e.startsWith('1|')))
          .toList();

  bool isDone(FeedbackAction action) =>
      _history().any((h) => h.$1 == action.title && h.$2);

  void markDone(FeedbackAction action) {
    final old =
        Prefs.getStringList(_key('ai_feedback_history_v1')) ?? const <String>[];
    final list = [
      ...old.where((e) => e.substring(e.indexOf('|') + 1) != action.title),
      '1|${action.title}',
    ];
    Prefs.setStringList(
      _key('ai_feedback_history_v1'),
      list.length > 30 ? list.sublist(list.length - 30) : list,
    );
    notifyListeners();
  }

  void _remember(AiFeedback f) {
    final old =
        Prefs.getStringList(_key('ai_feedback_history_v1')) ?? const <String>[];
    final fresh = f.actions
        .map((a) => '0|${a.title}')
        .where(
          (n) => !old.any(
            (o) =>
                o.substring(o.indexOf('|') + 1) ==
                n.substring(n.indexOf('|') + 1),
          ),
        )
        .toList();
    final all = [...old, ...fresh];
    Prefs.setStringList(
      _key('ai_feedback_history_v1'),
      all.length > 30 ? all.sublist(all.length - 30) : all,
    );
  }

  String dataKey(JourneyData d) =>
      '${Dates.iso(Dates.today())}|${d.txs.length}|${d.health.total}|${d.state.goals.length}|${d.state.budgets.length}|${d.state.debts.length}';

  /// Generates new feedback; [force] = user tapped "perbarui".
  Future<void> refresh(
    JourneyData d,
    CharacterConfig mentor,
    RiskLevel risk,
    Map<String, String> answers, {
    bool force = false,
  }) async {
    ensureLoaded();
    if (loading) return;
    final existing = current;
    if (!force && existing != null && existing.dataKey == dataKey(d)) return;
    if (!force &&
        existing != null &&
        Dates.sameDay(existing.date, Dates.today()) &&
        existing.fromAi)
      return; // once a day automatically
    loading = true;
    notifyListeners();
    final local = localFeedback(d, mentor, risk);
    // The server enforces the daily AI allowance (shared with the coach and AI receipts); over it, the local analysis is used.
    AiFeedback result;
    try {
      result =
          _parse(
            await AiClient.complete(_prompt(d, mentor, risk, answers, local)),
            d,
          ) ??
          local;
    } catch (e) {
      debugPrint('AiFeedback: AI unavailable: ${e.runtimeType}');
      result = local;
    }
    current = result;
    Prefs.setString(_key('ai_feedback_v1'), _encode(result));
    _remember(result);
    loading = false;
    notifyListeners();
  }

  // ── Prompt ──────────────────────────────────────────────────────────────

  String _prompt(
    JourneyData d,
    CharacterConfig mentor,
    RiskLevel risk,
    Map<String, String> answers,
    AiFeedback local,
  ) {
    Persona? persona;
    try {
      persona = RiskProfile.fromAnswers(answers).persona;
    } catch (_) {}
    final tone = switch (risk) {
      RiskLevel.low => 'hangat dan menyemangati',
      RiskLevel.medium => 'suportif tapi lugas, tunjukkan sinyal waspada',
      RiskLevel.high =>
        'tegas dan protektif (zona bahaya), tetap tanpa menghakimi',
    };
    final hist = _history();
    final past = hist
        .skip(hist.length > 8 ? hist.length - 8 : 0)
        .map((h) => '${h.$2 ? 'SUDAH' : 'BELUM'} dilakukan: ${h.$1}')
        .join('; ');
    final profile = jsonEncode({
      'mentorName': mentor.name,
      'persona': persona == null
          ? null
          : '${persona.label} — ${persona.description}',
      'mainGoalAndDream': d.state.profile.dream,
      'riskTier': risk.label,
      'healthScore': d.health.total,
      'healthParts': {for (final p in d.health.parts) p.$1: p.$2},
      'healthChangeVsLastMonth': d.healthDelta,
      'level': '${d.level.level.number} ${d.level.level.title}',
      'streakDays': d.streakInfo.days,
      'freedomProgressPct': (d.plan.progress * 100).round(),
      'freedomEta': d.plan.yearsLabel,
      'projectedMonthExpense': projectedMonthExpense(d.txs).round(),
      'detectedInsights': smartInsights(
        d,
      ).map((i) => '${i.title}: ${i.body}').toList(),
    });
    return '''
Kamu adalah ${mentor.name}, pembimbing finansial pribadi di aplikasi "kavushion". Tulis feedback mendalam dan personal untuk SATU user ini dalam Bahasa Indonesia (sapa "kamu"), nada $tone.

Aturan:
- Gunakan HANYA data di bawah; sebut angka Rupiah nyata, persentase, dan perbandingan bulan lalu. Jangan mengarang.
- Hubungkan saran dengan tujuan/impian dan persona user.
- Lihat riwayat saran: akui yang SUDAH dilakukan, jangan ulangi saran yang sama persis; kalau saran lama BELUM dilakukan, buat versi yang lebih kecil/mudah.
- 3 aksi prioritas, spesifik dan realistis (nominal/tanggal/kategori), masing-masing dengan dampak terukur.
- Jangan rekomendasikan produk/aset investasi spesifik, kripto, leverage, atau pinjaman. Bukan nasihat keuangan profesional.

Profil & sinyal: $profile
Data keuangan: ${coachContext(d)}
Riwayat saran sebelumnya: ${past.isEmpty ? 'belum ada' : past}
Analisis otomatis (boleh diperdalam): ${local.summary}

Balas HANYA JSON valid:
{"headline":"maks 60 karakter","summary":"2-3 kalimat diagnosis inti","strengths":["..."],"risks":["..."],"actions":[{"title":"maks 50 karakter","detail":"langkah konkret","impact":"dampak terukur"}],"focus":"1 metrik untuk dipantau minggu ini","encouragement":"1 kalimat terkait impian user"}
''';
  }

  AiFeedback? _parse(String raw, JourneyData d) {
    try {
      final o = Map<String, dynamic>.from(
        jsonDecode(AiClient.cleanJson(raw)) as Map,
      );
      List<String> list(String k) => (o[k] as List? ?? const [])
          .map((e) => e.toString())
          .where((s) => s.trim().isNotEmpty)
          .take(4)
          .toList();
      final actions = <FeedbackAction>[];
      for (final a in jsonObjects(o['actions'])) {
        final t = a.str('title');
        if (t == null) continue;
        actions.add(
          FeedbackAction(
            t.length > 70 ? t.substring(0, 70) : t,
            a.str('detail') ?? '',
            a.str('impact') ?? '',
          ),
        );
        if (actions.length == 3) break;
      }
      final headline = o.str('headline');
      if (headline == null || headline.trim().isEmpty || actions.isEmpty)
        return null;
      return AiFeedback(
        Dates.today(),
        headline.length > 80 ? headline.substring(0, 80) : headline,
        o.str('summary') ?? '',
        list('strengths'),
        list('risks'),
        actions,
        o.str('focus') ?? '',
        o.str('encouragement') ?? '',
        true,
        dataKey(d),
      );
    } catch (e) {
      debugPrint('AiFeedback: parse failed: $e');
      return null;
    }
  }

  // ── Deterministic fallback (also the baseline the AI deepens) ───────────

  AiFeedback localFeedback(
    JourneyData d,
    CharacterConfig mentor,
    RiskLevel risk,
  ) {
    final strengths = <String>[];
    final risks = <String>[];
    final actions = <FeedbackAction>[];
    final parts = {for (final p in d.health.parts) p.$1: p.$2};
    (String, int)? best, worst;
    for (final p in d.health.parts) {
      if (best == null || p.$2 > best.$2) best = p;
      if (worst == null || p.$2 < worst.$2) worst = p;
    }
    if (d.streakInfo.days >= 3)
      strengths.add('Konsisten mencatat ${d.streakInfo.days} hari beruntun');
    if (best != null && best.$2 >= 70)
      strengths.add('${best.$1} kuat (${best.$2}/100)');
    final sr = d.month.savingRate;
    if (sr != null && sr > 0)
      strengths.add('Menyisakan ${sr.round()}% pemasukan bulan ini');

    final projected = projectedMonthExpense(d.txs);
    final income = d.month.income > 0
        ? d.month.income
        : d.state.profile.monthlyIncome;
    if (income > 0 && projected > income) {
      risks.add(
        'Proyeksi pengeluaran ${formatIdrCompact(projected)} melebihi pemasukan ${formatIdrCompact(income)}',
      );
    }
    if (worst != null && worst.$2 < 50)
      risks.add('${worst.$1} masih lemah (${worst.$2}/100)');
    for (final b in d.state.budgets.where(
      (b) => categorySpent(d.txs, b.category) > b.limit,
    )) {
      risks.add('Budget ${b.category} terlewati');
    }

    CategoryChange? topUp;
    for (final c in categoryChanges(d.txs, YearMonth.now(), samePeriod: true)) {
      if (c.diff > 0 && !isEssential(c.category)) {
        topUp = c;
        break;
      }
    }
    if (topUp != null) {
      actions.add(
        FeedbackAction(
          'Rem ${topUp.category} 15% minggu ini',
          '${topUp.category} naik ${formatIdrCompact(topUp.diff)} dari periode yang sama bulan lalu. Tetapkan batas harian ${formatIdrCompact(topUp.now / Dates.today().day * 0.85)}.',
          'Hemat sekitar ${formatIdrCompact(topUp.now * 0.15)} bulan ini',
        ),
      );
    }
    if ((parts['Dana darurat'] ?? 100) < 60 &&
        d.state.profile.essentialExpense > 0) {
      final weekly =
          (d.state.profile.essentialExpense * 0.05 / 10000).round() * 10000.0;
      actions.add(
        FeedbackAction(
          'Sisihkan ${formatIdrCompact(weekly)}/minggu ke dana darurat',
          'Buat tujuan Dana Darurat dan aktifkan auto-save 10%.',
          'Dana darurat naik ±${formatIdrCompact(weekly * 4)} per bulan',
        ),
      );
    }
    Debt? topDebt;
    for (final x in d.state.debts.where((x) => !x.paidOff)) {
      if (topDebt == null || x.interest > topDebt.interest) topDebt = x;
    }
    if (topDebt != null) {
      actions.add(
        FeedbackAction(
          'Prioritaskan ${topDebt.name}',
          'Bunga tertinggi (${topDebt.interest.toStringAsFixed(1)}%/th). Tambah ${formatIdrCompact(topDebt.monthlyPayment * 0.1)} di atas cicilan.',
          'Lunas lebih cepat & hemat bunga',
        ),
      );
    }
    if (d.state.budgets.isEmpty) {
      actions.add(
        const FeedbackAction(
          'Pasang 1 budget kategori terbesar',
          'Mulai dari kategori dengan pengeluaran tertinggi bulan ini.',
          'Membuka fase Control Your Money',
        ),
      );
    }
    if (actions.length < 3) {
      actions.add(
        const FeedbackAction(
          'Check-in harian 7 hari',
          'Buka app tiap malam dan catat semua transaksi hari itu.',
          'Data akurat = insight lebih tajam',
        ),
      );
    }

    final headline = switch (risk) {
      RiskLevel.high => 'Saatnya mode bertahan, kita stabilkan dulu',
      RiskLevel.medium => 'Ada sinyal waspada yang perlu dirapikan',
      RiskLevel.low => 'Keuanganmu di jalur yang baik',
    };
    final delta = d.healthDelta;
    return AiFeedback(
      Dates.today(),
      headline,
      'Health score kamu ${d.health.total}/100${delta != null ? ' (${delta >= 0 ? '+' : ''}$delta dari bulan lalu)' : ''}. '
          'Titik terlemah: ${worst?.$1 ?? '-'}. Proyeksi pengeluaran bulan ini ${formatIdrCompact(projected)}.',
      strengths.isEmpty
          ? ['Kamu sudah mulai mencatat — fondasi semua progres']
          : strengths,
      risks,
      actions.take(3).toList(),
      worst != null
          ? '${worst.$1}: naikkan dari ${worst.$2} ke ${(worst.$2 + 10).clamp(0, 100)}'
          : 'Konsistensi mencatat',
      '${mentor.name} percaya kamu bisa — satu langkah kecil hari ini.',
      false,
      dataKey(d),
    );
  }

  // ── Persistence ─────────────────────────────────────────────────────────

  String _encode(AiFeedback f) => jsonEncode({
    'date': Dates.iso(f.date),
    'headline': f.headline,
    'summary': f.summary,
    'strengths': f.strengths,
    'risks': f.risks,
    'actions': [
      for (final a in f.actions)
        {'title': a.title, 'detail': a.detail, 'impact': a.impact},
    ],
    'focus': f.focus,
    'encouragement': f.encouragement,
    'fromAi': f.fromAi,
    'dataKey': f.dataKey,
  });

  AiFeedback? _decode(String? raw) {
    final o = decodeJsonObject(raw);
    if (o == null) return null;
    try {
      List<String> list(String k) =>
          (o[k] as List? ?? const []).map((e) => e.toString()).toList();
      return AiFeedback(
        Dates.parseDate(o.str('date'))!,
        o.str('headline') ?? '',
        o.str('summary') ?? '',
        list('strengths'),
        list('risks'),
        [
          for (final a in jsonObjects(o['actions']))
            FeedbackAction(
              a.str('title') ?? '',
              a.str('detail') ?? '',
              a.str('impact') ?? '',
            ),
        ],
        o.str('focus') ?? '',
        o.str('encouragement') ?? '',
        o.str('fromAi') == 'true',
        o.str('dataKey') ?? '',
      );
    } catch (_) {
      return null;
    }
  }
}

/// Instant, local feedback right after recording a transaction (budget pace + goal context).
String? transactionFeedback(
  JourneyData d,
  String type,
  String category,
  double amount,
) {
  if (type == 'expense') {
    Budget? b;
    for (final x in d.state.budgets) {
      if (x.category.toLowerCase() == category.toLowerCase()) b = x;
    }
    if (b != null) {
      final spent = categorySpent(d.txs, b.category) + amount;
      final month = YearMonth.now();
      final daysLeft = month.lengthOfMonth - Dates.today().day + 1;
      final left = b.limit - spent;
      if (left < 0)
        return '⚠️ Budget ${b.category} terlewati ${formatIdrCompact(-left)}. Coba tahan kategori ini sampai akhir bulan.';
      return '${b.category}: ${(spent / b.limit * 100).round()}% budget terpakai · sisa ${formatIdrCompact(left)} untuk $daysLeft hari (≈${formatIdrCompact(left / daysLeft)}/hari)';
    }
    final amounts = d.txs
        .where(
          (t) =>
              t.type == 'expense' &&
              (t.category ?? '').toLowerCase() == category.toLowerCase(),
        )
        .map((t) => t.amount)
        .toList();
    if (amounts.length >= 3) {
      final avg = amounts.reduce((a, b) => a + b) / amounts.length;
      if (amount > avg * 2)
        return '🔎 ${formatIdrCompact(amount)} untuk $category, 2× lebih besar dari biasanya (${formatIdrCompact(avg)}).';
    }
  }
  if (type == 'income') {
    Goal? goal;
    for (final g in d.state.goals.where((g) => !g.done)) {
      if (goal == null || (g.target - g.saved) < (goal.target - goal.saved))
        goal = g;
    }
    if (goal != null) {
      return '💡 Sisihkan 10% (${formatIdrCompact(amount * 0.1)}) ke ${goal.emoji} ${goal.name}? Sisa target ${formatIdrCompact(goal.target - goal.saved)}.';
    }
  }
  return null;
}
