import 'dart:convert';

import '../../core/services/prefs.dart';
import '../closeday/calm_mode.dart';
import '../journey/freedom_map.dart';
import '../journey/journey.dart';

/// What the person wants to reach (R-02). Several can be chosen.
enum ReasonGoal {
  emergency(
    'Dana darurat',
    'Tenang jika ada kejadian mendadak',
    'Dana darurat 1 bulan',
  ),
  debtFree(
    'Bebas dari utang',
    'Kurangi cicilan dan bunga',
    'Rencana melunasi utang',
  ),
  trip('Liburan impian', 'Menabung untuk satu tujuan', 'Tabungan liburan'),
  home(
    'Rumah atau kendaraan',
    'Uang muka dan cicilan terencana',
    'Uang muka pertama',
  ),
  freedom(
    'Bebas finansial',
    'Penghasilan pasif menutup kebutuhan',
    'Langkah menuju bebas finansial',
  );

  final String title;
  final String hint;

  /// Name of the 90-day milestone this goal adds to the plan.
  final String milestone;
  const ReasonGoal(this.title, this.hint, this.milestone);

  static ReasonGoal? parse(String? s) {
    for (final g in values) {
      if (g.name == s) return g;
    }
    return null;
  }
}

/// Why recording has been hard so far (V3-01). It decides the tone of the first plan.
enum Barrier {
  forget(
    'Sering lupa',
    'Ingat-ingat sore hari, sudah terlalu banyak',
    'Tutup Hari dalam 10 detik',
    'Kamu sering lupa dan ingin yang ringan. Kami bantu dengan pengingat tepat waktu dan konfirmasi satu ketuk.',
    ['Jalur kamu', 'Penjaga'],
  ),
  lazy(
    'Malas, terlalu ribet',
    'Mengetik tiap pengeluaran melelahkan',
    'Sesedikit mungkin mengetik',
    'Kamu malas mengetik, jadi yang utama adalah item yang sudah siap dan cukup kamu konfirmasi.',
    ['Jalur kamu', 'Praktis'],
  ),
  afraid(
    'Takut lihat angkanya',
    'Lebih nyaman tidak tahu',
    'Pelan-pelan, tanpa menghakimi',
    'Angka kami tampilkan seperlunya dan dengan nada tenang. Kamu yang menentukan kapan melihat lebih banyak.',
    ['Jalur kamu', 'Tenang'],
  ),
  noPoint(
    'Tidak tahu manfaatnya',
    'Dicatat pun, lalu apa?',
    'Lihat nilainya dulu',
    'Isi riwayat satu bulan dari impor dan lihat insight pertamamu hari ini, sebelum kamu mencatat apa pun.',
    ['Jalur kamu', 'Penasaran'],
  ),
  tooMuch(
    'Terlalu banyak sekaligus',
    'Mulai, lalu kewalahan',
    'Satu kebiasaan dulu',
    'Kami mulai dari satu kebiasaan saja: Tutup Hari. Fitur lain muncul bertahap.',
    ['Jalur kamu', 'Bertahap'],
  );

  final String title;
  final String hint;
  final String planTitle;
  final String planBody;
  final List<String> planTags;
  const Barrier(
    this.title,
    this.hint,
    this.planTitle,
    this.planBody,
    this.planTags,
  );

  /// People who find numbers stressful start in Mode tenang; everyone else can turn it on later.
  bool get startsCalm => this == afraid;

  static Barrier? parse(String? s) {
    for (final b in values) {
      if (b.name == s) return b;
    }
    return null;
  }
}

const _keep = Object();

/// The choices made while onboarding, kept on the device before an account exists.
class ReasonPlan {
  final Set<ReasonGoal> goals;
  final Barrier? barrier;
  final int hour;
  final int minute;
  final bool reminder;

  /// Wants to import a month of statements as soon as signed in (opens the importer once).
  final bool importFirst;

  /// Chose, after reading the purpose disclaimer, to record transactions from notifications. Opt-in: false
  /// unless the user agreed. Applied to the device-wide capture settings when the flow finishes.
  final bool autoCapture;

  /// The choices were already applied to the signed-in account (calm mode, import prompt).
  final bool applied;

  const ReasonPlan({
    this.goals = const {},
    this.barrier,
    this.hour = 20,
    this.minute = 30,
    this.reminder = true,
    this.importFirst = false,
    this.autoCapture = false,
    this.applied = false,
  });

  ReasonPlan copyWith({
    Set<ReasonGoal>? goals,
    Object? barrier = _keep,
    int? hour,
    int? minute,
    bool? reminder,
    bool? importFirst,
    bool? autoCapture,
    bool? applied,
  }) => ReasonPlan(
    goals: goals ?? this.goals,
    barrier: identical(barrier, _keep) ? this.barrier : barrier as Barrier?,
    hour: hour ?? this.hour,
    minute: minute ?? this.minute,
    reminder: reminder ?? this.reminder,
    importFirst: importFirst ?? this.importFirst,
    autoCapture: autoCapture ?? this.autoCapture,
    applied: applied ?? this.applied,
  );

  Map<String, Object?> toJson() => {
    'goals': [
      for (final g in ReasonGoal.values)
        if (goals.contains(g)) g.name,
    ],
    'barrier': barrier?.name,
    'hour': hour,
    'minute': minute,
    'reminder': reminder,
    'importFirst': importFirst,
    'autoCapture': autoCapture,
    'applied': applied,
  };

  static ReasonPlan fromJson(Object? o) {
    if (o is! Map) return const ReasonPlan();
    final h = o['hour'];
    final m = o['minute'];
    final goals = o['goals'];
    return ReasonPlan(
      goals: {
        if (goals is List)
          for (final g in goals)
            if (ReasonGoal.parse('$g') case final x?) x,
      },
      barrier: Barrier.parse(o['barrier'] as String?),
      hour: h is int && h >= 0 && h < 24 ? h : 20,
      minute: m is int && m >= 0 && m < 60 ? m : 30,
      reminder: o['reminder'] is bool ? o['reminder'] as bool : true,
      importFirst: o['importFirst'] == true,
      autoCapture: o['autoCapture'] == true,
      applied: o['applied'] == true,
    );
  }

  String get timeLabel =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}

/// Where the plan lives. Device-wide on purpose: it is written before sign-up and read after sign-in.
class ReasonPlanStore {
  ReasonPlanStore._();

  static const key = 'reason_plan_v1';

  static ReasonPlan read() {
    try {
      final raw = Prefs.getString(key);
      return raw == null
          ? const ReasonPlan()
          : ReasonPlan.fromJson(jsonDecode(raw));
    } catch (_) {
      return const ReasonPlan();
    }
  }

  static Future<void> write(ReasonPlan p) =>
      Prefs.setString(key, jsonEncode(p.toJson()));
}

/// One row of the 90-day plan (R-03).
class PlanStep {
  final String day;
  final String title;
  final String hint;

  /// "+10 XP" when the step pays XP, a short tag such as "Tahap" otherwise, null for none.
  final String? reward;
  final bool xp;
  const PlanStep(
    this.day,
    this.title,
    this.hint, {
    this.reward,
    this.xp = false,
  });
}

/// The 90-day plan for [p]. Only the first chosen goal gets its own milestone, so the plan stays five rows long.
/// XP amounts are the ones the app really pays; everything else is a target, shown as an estimate.
List<PlanStep> ninetyDayPlan(ReasonPlan p) {
  final goal = ReasonGoal.values.where(p.goals.contains).firstOrNull;
  return [
    PlanStep(
      'H1',
      'Tutup Hari pertama',
      'Konfirmasi catatan hari ini',
      reward: '+${Xp.checkIn} XP',
      xp: true,
    ),
    const PlanStep(
      'H7',
      'Minggu pertama',
      '5 dari 7 hari tertutup, satu atau dua hari terlewat tidak apa-apa',
    ),
    PlanStep(
      'H21',
      'Tahap 1 · ${freedomStageNames[0].$1}',
      freedomStageNames[0].$2,
      reward: 'Tahap',
    ),
    if (goal != null)
      PlanStep(
        'H60',
        goal.milestone,
        'Sisihkan sedikit tiap minggu ke tujuan ini',
        reward: '+${Xp.goal} XP',
        xp: true,
      ),
    PlanStep(
      'H90',
      'Tahap 2 · ${freedomStageNames[1].$1}',
      freedomStageNames[1].$2,
      reward: 'Tahap',
    ),
  ];
}

/// Applies the onboarding choices to the signed-in account, once: starts Mode tenang for people who find numbers
/// stressful. Returns true when the importer should be offered now (asked for during onboarding, not yet shown).
Future<bool> applyReasonPlanAfterSignIn() async {
  final p = ReasonPlanStore.read();
  if (p.applied || (p.barrier == null && !p.importFirst)) return false;
  if (p.barrier?.startsCalm ?? false) await CalmMode.set(true);
  await ReasonPlanStore.write(p.copyWith(applied: true));
  return p.importFirst;
}
