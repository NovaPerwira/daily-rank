// Versioned educational preferences; no investment score or allocation.
// Educational profile only — never a product recommendation.

const int assessmentVersion = 2;

class AssessmentOption {
  final String id;
  final String label;
  final int points;

  /// Exclusive options (e.g. "nggak tahu") clear every other checkbox.
  final bool exclusive;
  const AssessmentOption(this.id, this.label, [this.points = 0])
    : exclusive = false;
  const AssessmentOption.only(this.id, this.label)
    : points = 0,
      exclusive = true;
}

class AssessmentQuestion {
  final String id;
  final String chapter;
  final String title;
  final String hint;
  final List<AssessmentOption> options;

  /// Checkbox question; the answer is stored as comma-separated option ids.
  final bool multi;

  /// Only asked when the chosen goal is in this set (null = always asked).
  final Set<String>? goals;
  final Map<String, String> titleByGoal;

  const AssessmentQuestion(
    this.id,
    this.chapter,
    this.title,
    this.hint,
    this.options, {
    this.multi = false,
    this.goals,
    this.titleByGoal = const {},
  });

  bool isVisible(Map<String, String> answers) =>
      goals == null || selectedGoals(answers).any(goals!.contains);

  String titleFor(Map<String, String> answers) {
    for (final g in selectedGoals(answers)) {
      final t = titleByGoal[g];
      if (t != null) return t;
    }
    return title;
  }

  List<String> selected(String? answer) =>
      (answer == null || answer.isEmpty) ? const [] : answer.split(',');

  bool isValid(String? answer) {
    final ids = selected(answer);
    if (ids.isEmpty || (!multi && ids.length > 1)) return false;
    return ids.every((id) => options.any((o) => o.id == id));
  }

  /// New answer after tapping [option] on a checkbox question.
  String toggle(String? answer, String option) {
    final ids = selected(answer).toList();
    final exclusive = options.firstWhere((o) => o.id == option).exclusive;
    if (ids.remove(option)) return ids.join(',');
    if (exclusive) return option;
    ids.removeWhere((id) => options.any((o) => o.id == id && o.exclusive));
    return options
        .where((o) => o.id == option || ids.contains(o.id))
        .map((o) => o.id)
        .join(',');
  }

  int? pointsFor(String? answer) {
    for (final o in options) {
      if (o.id == answer) return o.points;
    }
    return null;
  }
}

/// The goal question is a checkbox list; its answer is comma-separated ids in option order.
List<String> selectedGoals(Map<String, String> answers) =>
    (answers['goal'] ?? '').split(',').where((e) => e.isNotEmpty).toList();

/// First checked goal; drives the plan and quests, the others only widen which detail questions appear.
String? primaryGoal(Map<String, String> answers) {
  final g = selectedGoals(answers);
  return g.isEmpty ? null : g.first;
}

class AssessmentChapter {
  final String id;
  final String title;
  final String emoji;
  const AssessmentChapter(this.id, this.title, this.emoji);
}

const assessmentChapters = [
  AssessmentChapter('goal', 'Misi Utama', '🎯'),
  AssessmentChapter('focus', 'Detail Misi', '🔍'),
  AssessmentChapter('capacity', 'Kondisi Keuangan', '🏰'),
  AssessmentChapter('literacy', 'Kuis Kilat', '📜'),
  AssessmentChapter('willingness', 'Sikap Risiko', '🔥'),
  AssessmentChapter('style', 'Gaya Main', '🎮'),
];

const _multiHint = 'Boleh pilih lebih dari satu.';

const assessmentQuestions = <AssessmentQuestion>[
  AssessmentQuestion(
    'goal',
    'goal',
    'Apa yang paling pengin kamu beresin duluan?',
    '$_multiHint Yang paling atas jadi prioritas utamamu.',
    [
      AssessmentOption('spending', 'Pengeluaranku masih berantakan'),
      AssessmentOption('reserve', 'Pengin punya dana darurat'),
      AssessmentOption('debt', 'Mau cepat lunasin utang'),
      AssessmentOption('save', 'Lagi nabung buat sesuatu'),
      AssessmentOption('invest', 'Mulai belajar investasi'),
    ],
    multi: true,
  ),

  // --- Mission details: shown depending on the chosen goal ---
  AssessmentQuestion(
    'spend_leak',
    'focus',
    'Biasanya uangmu paling cepat habis ke mana?',
    _multiHint,
    [
      AssessmentOption('food', 'Makan & jajan'),
      AssessmentOption('online', 'Belanja online / checkout dadakan'),
      AssessmentOption('hangout', 'Nongkrong & hiburan'),
      AssessmentOption('transport', 'Transportasi & bensin'),
      AssessmentOption('subs', 'Langganan (streaming, aplikasi, game)'),
      AssessmentOption('family', 'Kebutuhan keluarga'),
      AssessmentOption.only('unsure', 'Jujur, aku nggak tahu'),
    ],
    multi: true,
    goals: {'spending'},
  ),
  AssessmentQuestion(
    'tracking',
    'focus',
    'Selama ini kamu nyatet pengeluaran nggak?',
    'Nggak apa-apa kalau belum, justru di sini kita mulai.',
    [
      AssessmentOption('never', 'Belum pernah sama sekali'),
      AssessmentOption('stopped', 'Pernah, tapi sering lupa lalu berhenti'),
      AssessmentOption('sometimes', 'Kadang-kadang aja'),
      AssessmentOption('routine', 'Rutin tiap hari'),
    ],
    goals: {'spending'},
  ),
  AssessmentQuestion(
    'reserve_for',
    'focus',
    'Dana darurat ini buat jaga-jaga dari apa?',
    _multiHint,
    [
      AssessmentOption('job', 'Kehilangan kerja atau penghasilan'),
      AssessmentOption('health', 'Sakit atau biaya kesehatan'),
      AssessmentOption('repair', 'Kendaraan atau rumah rusak'),
      AssessmentOption('family', 'Keperluan mendadak keluarga'),
      AssessmentOption.only('calm', 'Biar tenang aja, apa pun kejadiannya'),
    ],
    multi: true,
    goals: {'reserve'},
  ),
  AssessmentQuestion(
    'debt_type',
    'focus',
    'Utangmu sekarang dari mana aja?',
    '$_multiHint Nominalnya nggak perlu disebut.',
    [
      AssessmentOption('cc', 'Kartu kredit'),
      AssessmentOption('paylater', 'Paylater'),
      AssessmentOption('pinjol', 'Pinjaman online'),
      AssessmentOption('bank', 'Cicilan bank (KPR, kendaraan, KTA)'),
      AssessmentOption('personal', 'Pinjam ke keluarga / teman'),
    ],
    multi: true,
    goals: {'debt'},
  ),
  AssessmentQuestion(
    'debt_status',
    'focus',
    'Bayar cicilannya sejauh ini gimana?',
    'Jawab jujur aja, ini cuma buat nentuin langkah pertama.',
    [
      AssessmentOption('smooth', 'Lancar, tinggal pengin cepat lunas'),
      AssessmentOption('tight', 'Lancar, tapi bikin napas sesak'),
      AssessmentOption('late', 'Kadang telat bayar'),
      AssessmentOption('overdue', 'Sudah ada yang nunggak'),
    ],
    goals: {'debt'},
  ),
  AssessmentQuestion(
    'save_for',
    'focus',
    'Lagi nabung buat apa nih?',
    _multiHint,
    [
      AssessmentOption('gadget', 'Gadget atau barang impian'),
      AssessmentOption('trip', 'Liburan'),
      AssessmentOption('wedding', 'Nikah'),
      AssessmentOption('home', 'DP rumah'),
      AssessmentOption('edu', 'Pendidikan'),
      AssessmentOption('vehicle', 'Kendaraan'),
      AssessmentOption.only('any', 'Belum spesifik, yang penting ada'),
    ],
    multi: true,
    goals: {'save'},
  ),
  AssessmentQuestion(
    'save_habit',
    'focus',
    'Sekarang nabungnya gimana?',
    'Semua cara sah, kita mulai dari kebiasaanmu sekarang.',
    [
      AssessmentOption('none', 'Belum mulai'),
      AssessmentOption('leftover', 'Kalau ada sisa di akhir bulan aja'),
      AssessmentOption('upfront', 'Langsung disisihkan pas gajian'),
      AssessmentOption('auto', 'Udah pakai autodebet'),
    ],
    goals: {'save'},
  ),
  AssessmentQuestion(
    'literacy',
    'focus',
    'Seberapa jauh kamu kenal investasi?',
    'Bukan ujian kok, materinya bisa diulang kapan aja.',
    [
      AssessmentOption('new', 'Masih awam banget'),
      AssessmentOption('basic', 'Tahu dasarnya'),
      AssessmentOption('tried', 'Pernah coba sedikit'),
      AssessmentOption('familiar', 'Udah cukup terbiasa'),
    ],
    goals: {'invest'},
  ),
  AssessmentQuestion(
    'invest_interest',
    'focus',
    'Yang pengin kamu pelajari duluan apa?',
    '$_multiHint Ini materi belajar, bukan rekomendasi produk.',
    [
      AssessmentOption('deposit', 'Deposito'),
      AssessmentOption('bonds', 'Obligasi / SBN'),
      AssessmentOption('funds', 'Reksa dana'),
      AssessmentOption('stocks', 'Saham'),
      AssessmentOption('gold', 'Emas'),
      AssessmentOption('crypto', 'Kripto'),
      AssessmentOption.only('unsure', 'Belum tahu, bantu aku pilih'),
    ],
    multi: true,
    goals: {'invest'},
  ),
  AssessmentQuestion(
    'horizon',
    'focus',
    'Kapan targetmu pengin tercapai?',
    'Tenggat cuma buat bantu bikin rencana, bukan nentuin risiko.',
    [
      AssessmentOption('lt1', 'Kurang dari 1 tahun', 0),
      AssessmentOption('1to3', '1–3 tahun', 1),
      AssessmentOption('3to5', '3–5 tahun', 2),
      AssessmentOption('gt5', 'Lebih dari 5 tahun', 3),
    ],
    goals: {'reserve', 'debt', 'save', 'invest'},
    titleByGoal: {
      'reserve': 'Kapan dana daruratnya pengin terkumpul?',
      'debt': 'Kapan kamu pengin semua utangnya lunas?',
      'save': 'Kapan tabungannya mau dipakai?',
      'invest': 'Rencananya mau belajar investasi untuk jangka berapa lama?',
    },
  ),
  AssessmentQuestion(
    'pain',
    'focus',
    'Apa yang paling bikin kamu keteteran?',
    '$_multiHint Nggak ada jawaban yang salah.',
    [
      AssessmentOption('forget', 'Sering lupa nyatet'),
      AssessmentOption('impulse', 'Gampang tergoda belanja'),
      AssessmentOption('irregular', 'Pendapatan nggak tentu'),
      AssessmentOption('obligations', 'Tagihan & kewajiban numpuk'),
      AssessmentOption('start', 'Bingung mulai dari mana'),
    ],
    multi: true,
  ),

  // --- Financial condition ---
  AssessmentQuestion(
    'income',
    'capacity',
    'Penghasilanmu biasanya kayak gimana?',
    'Nggak perlu sebut angka.',
    [
      AssessmentOption('none', 'Belum ada penghasilan', 0),
      AssessmentOption('variable', 'Nggak tentu tiap bulan', 1),
      AssessmentOption('fixed', 'Tetap tiap bulan', 2),
      AssessmentOption('fixed_plus', 'Tetap, plus ada sampingan', 3),
    ],
  ),
  AssessmentQuestion(
    'needs',
    'capacity',
    'Setelah bayar kebutuhan pokok dan cicilan, sisa uangmu biasanya…',
    'Jujur aja, ini cuma buat nentuin langkah pertamamu.',
    [
      AssessmentOption('short', 'Malah sering kurang', 0),
      AssessmentOption('even', 'Pas-pasan', 1),
      AssessmentOption('some', 'Ada sisa sedikit', 2),
      AssessmentOption('plenty', 'Sisa lumayan banyak', 3),
    ],
  ),
  AssessmentQuestion(
    'reserve',
    'capacity',
    'Kalau tiba-tiba nggak ada pemasukan, tabunganmu cukup buat berapa lama?',
    'Kira-kira aja, dihitung dari pengeluaran bulananmu.',
    [
      AssessmentOption('none', 'Belum punya tabungan cadangan', 0),
      AssessmentOption('lt3', 'Kurang dari 3 bulan', 1),
      AssessmentOption('3to6', '3–6 bulan', 2),
      AssessmentOption('gt6', 'Lebih dari 6 bulan', 3),
    ],
  ),

  // --- Investing only ---
  AssessmentQuestion(
    'quiz_return',
    'literacy',
    'Kalau ada investasi yang janji untungnya tinggi, biasanya…',
    'Kuis kilat. Salah juga nggak apa-apa, nanti dibahas bareng.',
    [
      AssessmentOption('risk', 'Risikonya juga tinggi', 1),
      AssessmentOption('safe', 'Pasti lebih aman', 0),
      AssessmentOption('none', 'Nggak ada hubungannya', 0),
    ],
    goals: {'invest'},
  ),
  AssessmentQuestion(
    'quiz_diversify',
    'literacy',
    '“Jangan taruh semua telur di satu keranjang” maksudnya…',
    'Satu kuis lagi, habis ini selesai.',
    [
      AssessmentOption('spread', 'Sebar dana biar risikonya berkurang', 1),
      AssessmentOption('remove', 'Biar risikonya hilang sama sekali', 0),
      AssessmentOption('focus', 'Fokus ke satu aset paling bagus', 0),
    ],
    goals: {'invest'},
  ),
  AssessmentQuestion(
    'drop',
    'willingness',
    'Misal nilai simulasi investasimu turun 20% dalam sebulan. Rasanya…',
    'Cuma gambaran awal, bukan penilaian siap investasi atau nggak.',
    [
      AssessmentOption('sell_all', 'Panik, pengin langsung berhenti', 0),
      AssessmentOption('sell_some', 'Pengin cari tahu dulu kenapa turun', 1),
      AssessmentOption('hold', 'Biasa aja, namanya juga naik-turun', 2),
      AssessmentOption('buy', 'Penasaran, malah pengin belajar lebih', 3),
    ],
    goals: {'invest'},
  ),
  AssessmentQuestion(
    'priority',
    'willingness',
    'Dari pilihan ini, mana yang paling “kamu banget”?',
    'Nggak ada jawaban benar atau salah.',
    [
      AssessmentOption('keep', 'Yang penting uangku nggak berkurang', 0),
      AssessmentOption(
        'beat_inflation',
        'Tumbuh dikit, asal di atas inflasi',
        1,
      ),
      AssessmentOption('balanced', 'Seimbang antara aman dan tumbuh', 2),
      AssessmentOption('max', 'Tumbuh maksimal walau naik-turun', 3),
    ],
    goals: {'invest'},
  ),

  // --- Play style ---
  AssessmentQuestion(
    'style',
    'style',
    'Kamu lebih suka dibantu dengan cara apa?',
    'Ini soal selera, bukan tes kepribadian.',
    [
      AssessmentOption('gentle', 'Pelan-pelan, langkah kecil aja'),
      AssessmentOption('structured', 'Pakai checklist & rencana yang rapi'),
      AssessmentOption('explore', 'Belajar sambil langsung praktik'),
      AssessmentOption('challenge', 'Dikasih tantangan biar semangat'),
    ],
  ),
  AssessmentQuestion(
    'intensity',
    'style',
    'Sehari mau dapat berapa quest?',
    'Bisa diubah kapan aja.',
    [
      AssessmentOption('light', 'Satu aja cukup'),
      AssessmentOption('standard', 'Tiga, yang standar'),
      AssessmentOption('hardcore', 'Banyak, aku mau ngebut belajar'),
    ],
  ),
  AssessmentQuestion(
    'reminder',
    'style',
    'Mau diingetin buat nyatet tiap hari?',
    'Izin notifikasi baru diminta setelah kamu login dan mengaktifkannya.',
    [
      AssessmentOption('none', 'Nggak usah dulu'),
      AssessmentOption('choose', 'Mau, nanti aku atur jamnya'),
    ],
  ),
];

/// Drops answers to questions hidden by the current goal or with stale ids.
Map<String, String> visibleAnswers(Map<String, String> answers) => {
  for (final q in assessmentQuestions)
    if (q.isVisible(answers) && q.isValid(answers[q.id])) q.id: answers[q.id]!,
};

enum Persona {
  guardian(
    'Guardian',
    '🛡️',
    'Si Penjaga',
    'Langkah kecil yang konsisten. Quest ringan, streak lembut, fokus rasa aman.',
  ),
  strategist(
    'Strategist',
    '📜',
    'Si Perencana',
    'Checklist, budget, dan milestone yang jelas. Kamu suka semuanya terukur.',
  ),
  explorer(
    'Explorer',
    '🧭',
    'Si Penjelajah',
    'Belajar sambil mencoba. Kartu materi, kuis, dan simulasi membuka jalanmu.',
  ),
  challenger(
    'Challenger',
    '⚔️',
    'Si Penantang',
    'Boss battle dan tantangan mingguan. Kamu termotivasi menaklukkan target.',
  );

  final String label;
  final String emoji;
  final String title;
  final String description;
  const Persona(this.label, this.emoji, this.title, this.description);

  static Persona fromStyle(String? style) => switch (style) {
    'structured' => strategist,
    'explore' => explorer,
    'challenge' => challenger,
    _ => guardian,
  };
}

/// Kept under the existing type name for repository compatibility.
/// This is an educational personalization, not an investment classification.
class RiskProfile {
  final Persona persona;
  final String goal;
  final String intensity;
  final String learningTrack;
  final String riskComfort;
  final String riskAssessmentStatus;
  final bool incomplete;
  final List<String> reasons;
  final List<String> starterQuests;

  const RiskProfile._({
    required this.persona,
    required this.goal,
    required this.intensity,
    required this.learningTrack,
    required this.riskComfort,
    required this.riskAssessmentStatus,
    required this.incomplete,
    required this.reasons,
    required this.starterQuests,
  });

  String get title => '${persona.label} • ${persona.title}';

  String get statusLabel {
    // Risk is only asked on the investing path; other goals are not "missing" anything.
    if (goal != 'invest')
      return 'Fokus fondasi — risiko investasi belum perlu dinilai';
    if (incomplete) return 'Data belum cukup — risiko belum dinilai';
    return 'Preferensi awal — bukan asesmen investasi';
  }

  String get tempoLabel => switch (intensity) {
    'standard' => 'Standar',
    'hardcore' => 'Intensif',
    _ => 'Ringan',
  };

  Map<String, dynamic> toJson() => {
    'version': assessmentVersion,
    'ruleVersion': 4,
    'primaryGoal': goal,
    'persona': persona.name,
    'intensity': intensity,
    'learningTrack': learningTrack,
    'riskComfort': riskComfort,
    'riskAssessmentStatus': riskAssessmentStatus,
    'reasons': reasons,
  };

  factory RiskProfile.fromAnswers(Map<String, String> answers) {
    // Ignore unknown option values rather than treating them as safe answers.
    final a = visibleAnswers(answers);
    final goalIds = selectedGoals(a);
    final goal = goalIds.isEmpty ? null : goalIds.first;
    final interested = goalIds.contains('invest');
    final contradictory =
        (a['drop'] == 'buy' && a['priority'] == 'keep') ||
        (a['drop'] == 'sell_all' && a['priority'] == 'max');
    final incomplete =
        !interested ||
        contradictory ||
        [
          'horizon',
          'income',
          'needs',
          'reserve',
          'drop',
          'quiz_return',
          'quiz_diversify',
        ].any((k) => a[k] == null);
    final comfort = switch (a['drop']) {
      'sell_all' => 'cautious',
      'sell_some' => 'understand',
      'hold' || 'buy' => 'open',
      _ => 'unknown',
    };
    final knowledge =
        a['quiz_return'] == 'risk' && a['quiz_diversify'] == 'spread';
    final stabilize = a['needs'] == 'short' || a['debt_status'] == 'overdue';
    final foundation =
        a['reserve'] == null || a['reserve'] == 'none' || a['reserve'] == 'lt3';
    final track = stabilize
        ? 'stabilize'
        : foundation
        ? 'foundation'
        : (interested && !knowledge)
        ? 'beginner'
        : (goal ?? 'general');
    final reasons = <String>[
      if (stabilize)
        'Kebutuhan atau kewajiban belum stabil; mulai dengan memetakan arus kas.',
      if (foundation)
        'Cadangan belum ada, terbatas, atau belum diketahui; pahami kebutuhan cadangan tanpa target nominal otomatis.',
      if (interested && !knowledge)
        'Cek pemahaman belum lengkap atau belum tepat; materi dasar tersedia tanpa hukuman.',
      if (incomplete && interested)
        'Jawaban belum cukup atau belum konsisten. Tidak ada kesimpulan kesiapan investasi.',
      'Gaya bantuan mengikuti pilihanmu; intensitas hanya mengatur tempo, bukan risiko atau nominal uang.',
    ];
    final quests = <String>[
      'Review catatan hari ini, termasuk jika tidak ada transaksi',
      if (stabilize)
        'Petakan kebutuhan pokok dan kewajiban'
      else if (foundation)
        'Pelajari cadangan dan susun rencana sesuai kondisi'
      else
        switch (goal) {
          'spending' => 'Catat semua pengeluaran hari ini, sekecil apa pun',
          'debt' => 'Tulis daftar utang: sisa, cicilan, dan jatuh tempo',
          'save' => 'Tentukan nama dan tanggal target tabunganmu',
          _ => 'Tinjau tujuan dan budget milikmu sendiri',
        },
      switch (goal) {
        'invest' => 'Selesaikan materi: Risiko & Diversifikasi',
        'debt' => 'Selesaikan materi: Strategi melunasi utang',
        'save' => 'Selesaikan materi: Nabung pakai target',
        'reserve' => 'Selesaikan materi: Dana darurat itu buat apa',
        _ => 'Selesaikan materi: Kenali arus kas',
      },
    ];
    return RiskProfile._(
      persona: Persona.fromStyle(a['style']),
      goal: goal ?? 'spending',
      intensity: a['intensity'] ?? 'light',
      learningTrack: track,
      riskComfort: interested ? comfort : 'unknown',
      riskAssessmentStatus: incomplete ? 'insufficient' : 'preliminary',
      incomplete: incomplete,
      reasons: reasons,
      starterQuests: quests,
    );
  }
}
