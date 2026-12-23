import '../../core/util/format.dart';
import '../onboarding/assessment.dart';

// Turns onboarding answers into concrete, educational next steps.
// Never recommends a product, amount or allocation.

class PersonalQuest {
  final String id;
  final String icon;
  final String title;
  final String detail;
  const PersonalQuest(this.id, this.icon, this.title, this.detail);
}

class InvestTopic {
  final String id;
  final String title;
  final String body;
  const InvestTopic(this.id, this.title, this.body);
}

const investTopics = [
  InvestTopic(
    'deposit',
    'Deposito',
    'Simpanan berjangka di bank. Bunganya sudah diketahui di awal dan dijamin LPS sampai batas tertentu, tapi dananya terkunci sampai jatuh tempo.',
  ),
  InvestTopic(
    'bonds',
    'Obligasi / SBN',
    'Surat utang: kamu meminjamkan uang ke pemerintah atau perusahaan lalu dapat kupon. Risikonya penerbit gagal bayar dan harga berubah kalau dijual sebelum jatuh tempo.',
  ),
  InvestTopic(
    'funds',
    'Reksa dana',
    'Dana banyak orang yang dikelola manajer investasi. Jenisnya beragam, dari pasar uang sampai saham, dengan risiko berbeda. Cek izinnya di OJK.',
  ),
  InvestTopic(
    'stocks',
    'Saham',
    'Bukti kepemilikan sebagian perusahaan. Nilainya bisa naik-turun tajam dalam waktu singkat.',
  ),
  InvestTopic(
    'gold',
    'Emas',
    'Sering dipakai untuk menjaga nilai jangka panjang. Harganya tetap bisa turun, dan ada selisih harga beli dan jual.',
  ),
  InvestTopic(
    'crypto',
    'Kripto',
    'Aset digital yang sangat fluktuatif. Pastikan platformnya terdaftar di otoritas berwenang; nilainya bisa turun drastis.',
  ),
];

const _logQuest = PersonalQuest(
  'log',
  '📝',
  'Catat transaksi hari ini',
  'Nggak ada transaksi? Check-in aja, itu juga dihitung.',
);

/// Fillers when the answers don't produce enough specific quests.
const _generalQuests = [
  PersonalQuest(
    'gen_yesterday',
    '🔙',
    'Lihat lagi pengeluaran kemarin',
    'Ada yang kelupaan dicatat?',
  ),
  PersonalQuest(
    'gen_balance',
    '👛',
    'Cocokkan saldo dompet dengan catatan',
    'Selisih kecil wajar, yang penting tahu.',
  ),
  PersonalQuest(
    'gen_learn',
    '📚',
    'Baca satu materi di Belajar & review',
    'Cukup satu, lima menit aja.',
  ),
  PersonalQuest(
    'gen_trim',
    '✂️',
    'Pilih satu hal yang mau dihemat minggu ini',
    'Satu aja, biar gampang dijalanin.',
  ),
];

const _questsByOption = <String, PersonalQuest>{
  // Spending
  'spend_leak:food': PersonalQuest(
    'leak_food',
    '🍜',
    'Pantau jajan & makan hari ini',
    'Catat tiap jajan, sekecil apa pun. Lihat totalnya malam nanti.',
  ),
  'spend_leak:online': PersonalQuest(
    'leak_online',
    '🛒',
    'Tahan checkout dadakan',
    'Masukkan ke keranjang dulu, putuskan besok.',
  ),
  'spend_leak:hangout': PersonalQuest(
    'leak_hangout',
    '☕',
    'Pilih nongkrong yang paling worth it',
    'Minggu ini cukup yang paling kamu tunggu-tunggu.',
  ),
  'spend_leak:transport': PersonalQuest(
    'leak_transport',
    '🚗',
    'Catat ongkos transport & bensin',
    'Biar ketahuan berapa sebenarnya biaya jalanmu.',
  ),
  'spend_leak:subs': PersonalQuest(
    'leak_subs',
    '📺',
    'Cek langganan yang jarang dipakai',
    'Streaming, aplikasi, game: mana yang bisa di-pause?',
  ),
  'spend_leak:family': PersonalQuest(
    'leak_family',
    '👨‍👩‍👧',
    'Catat kebutuhan keluarga terpisah',
    'Biar kelihatan jelas mana untuk keluarga, mana untuk diri sendiri.',
  ),
  'spend_leak:unsure': PersonalQuest(
    'leak_unsure',
    '🔎',
    'Lihat 3 hari terakhir: uang paling banyak ke mana?',
    'Cukup lihat, nggak perlu langsung diubah.',
  ),
  'tracking:never': PersonalQuest(
    'track_first',
    '✍️',
    'Catat satu transaksi pakai kalimat singkat',
    'Contoh: "makan siang 25rb". Segitu aja cukup.',
  ),
  'tracking:stopped': PersonalQuest(
    'track_restart',
    '🔁',
    'Mulai lagi dari satu catatan',
    'Nggak perlu nyusul yang kelewat. Mulai dari hari ini.',
  ),
  // Emergency fund
  'reserve_for:job': PersonalQuest(
    'reserve_job',
    '💼',
    'Hitung berapa bulan kamu bisa bertahan tanpa gaji',
    'Bandingkan tabungan dengan pengeluaran pokok sebulan.',
  ),
  'reserve_for:health': PersonalQuest(
    'reserve_health',
    '🏥',
    'Cek BPJS atau asuransi kesehatanmu masih aktif',
    'Perlindungan yang aktif bikin dana darurat lebih awet.',
  ),
  'reserve_for:repair': PersonalQuest(
    'reserve_repair',
    '🔧',
    'Catat biaya servis rutin kendaraan atau rumah',
    'Yang rutin bisa direncanakan, bukan dadakan.',
  ),
  'reserve_for:family': PersonalQuest(
    'reserve_family',
    '🤝',
    'Tentukan batas bantuan keluarga bulan ini',
    'Membantu tetap bisa, asal kebutuhanmu juga aman.',
  ),
  'reserve_for:calm': PersonalQuest(
    'reserve_calm',
    '🛡️',
    'Pisahkan dana darurat dari uang harian',
    'Dompet atau rekening terpisah bikin nggak gampang terpakai.',
  ),
  // Debt
  'debt_type:cc': PersonalQuest(
    'debt_cc',
    '💳',
    'Cek tagihan kartu kredit',
    'Bayar penuh atau minimum? Bunga dihitung dari sisa tagihan.',
  ),
  'debt_type:paylater': PersonalQuest(
    'debt_paylater',
    '🧾',
    'Cek sisa paylater & nonaktifkan yang nggak dipakai',
    'Makin sedikit akun aktif, makin kecil godaannya.',
  ),
  'debt_type:pinjol': PersonalQuest(
    'debt_pinjol',
    '⚠️',
    'Pastikan pinjolmu terdaftar di OJK',
    'Cek daftar resminya di situs OJK sebelum bayar atau pinjam lagi.',
  ),
  'debt_type:bank': PersonalQuest(
    'debt_bank',
    '🏦',
    'Cek tanggal autodebet cicilan bank',
    'Pastikan saldo cukup sehari sebelumnya.',
  ),
  'debt_type:personal': PersonalQuest(
    'debt_personal',
    '🗓️',
    'Sepakati jadwal bayar dengan keluarga/teman',
    'Jadwal yang jelas bikin hubungan tetap nyaman.',
  ),
  'debt_status:late': PersonalQuest(
    'debt_remind',
    '⏰',
    'Pasang pengingat H-3 jatuh tempo',
    'Biar nggak kena denda keterlambatan lagi.',
  ),
  'debt_status:overdue': PersonalQuest(
    'debt_talk',
    '📞',
    'Hubungi pemberi pinjaman soal keringanan',
    'Tanyakan opsi restrukturisasi. Lebih cepat lebih baik.',
  ),
  // Saving
  'save_habit:none': PersonalQuest(
    'save_start',
    '🌱',
    'Sisihkan sedikit hari ini',
    'Nominalnya bebas. Yang penting mulai kebiasaannya.',
  ),
  'save_habit:leftover': PersonalQuest(
    'save_first',
    '🔄',
    'Coba sisihkan di awal, bukan dari sisa',
    'Pindahkan ke tabungan begitu uang masuk.',
  ),
  'save_habit:upfront': PersonalQuest(
    'save_check',
    '📈',
    'Cek progres tabunganmu',
    'Udah berapa persen dari target?',
  ),
  'save_habit:auto': PersonalQuest(
    'save_check',
    '📈',
    'Cek progres tabunganmu',
    'Udah berapa persen dari target?',
  ),
  // Investing
  'literacy:new': PersonalQuest(
    'invest_term',
    '📖',
    'Pelajari satu istilah investasi',
    'Misalnya: imbal hasil, risiko, atau likuiditas.',
  ),
  // Pain points
  'pain:forget': PersonalQuest(
    'pain_forget',
    '⚡',
    'Catat langsung setelah bayar',
    'Selagi masih ingat, 10 detik aja.',
  ),
  'pain:impulse': PersonalQuest(
    'pain_impulse',
    '⏳',
    'Tunda 24 jam sebelum beli yang nggak direncanakan',
    'Kalau besok masih pengin, baru pertimbangkan.',
  ),
  'pain:irregular': PersonalQuest(
    'pain_irregular',
    '💵',
    'Catat pemasukan begitu masuk',
    'Biar tahu rata-rata pemasukanmu sebulan.',
  ),
  'pain:obligations': PersonalQuest(
    'pain_obligations',
    '📋',
    'Daftar tagihan bulan ini & tanggalnya',
    'Listrik, internet, cicilan, semuanya di satu tempat.',
  ),
  'pain:start': PersonalQuest(
    'pain_start',
    '👣',
    'Cukup satu langkah kecil hari ini',
    'Buka aplikasi dan catat satu hal. Itu udah progres.',
  ),
};

const _goalQuests = <String, PersonalQuest>{
  'spending': PersonalQuest(
    'goal_spending',
    '🧭',
    'Kelompokkan pengeluaran minggu ini',
    'Mana kebutuhan, mana keinginan?',
  ),
  'reserve': PersonalQuest(
    'goal_reserve',
    '🧮',
    'Hitung pengeluaran pokok sebulan',
    'Ini patokan dana daruratmu.',
  ),
  'debt': PersonalQuest(
    'goal_debt',
    '📝',
    'Tulis daftar utang: sisa, cicilan, jatuh tempo',
    'Semua di satu daftar biar kelihatan mana yang didahulukan.',
  ),
  'save': PersonalQuest(
    'goal_save',
    '🎯',
    'Tentukan nama dan tanggal target tabunganmu',
    'Isi di Tujuan & budget.',
  ),
  'invest': PersonalQuest(
    'goal_invest',
    '🎲',
    'Selesaikan materi Risiko & Diversifikasi',
    'Fondasi sebelum mengenal instrumen apa pun.',
  ),
};

const _weeklyChallenges = <String, PersonalQuest>{
  'spending': PersonalQuest(
    'week_spending',
    '⚔️',
    'Seminggu tanpa checkout dadakan',
    'Semua belanja online harus lewat aturan 24 jam.',
  ),
  'reserve': PersonalQuest(
    'week_reserve',
    '⚔️',
    'Isi dana darurat 3 kali minggu ini',
    'Nominal bebas, yang dihitung konsistensinya.',
  ),
  'debt': PersonalQuest(
    'week_debt',
    '⚔️',
    'Seminggu tanpa utang atau paylater baru',
    'Bertahan 7 hari, lalu ulangi.',
  ),
  'save': PersonalQuest(
    'week_save',
    '⚔️',
    'Nabung 3 kali minggu ini',
    'Nominal bebas, yang dihitung konsistensinya.',
  ),
  'invest': PersonalQuest(
    'week_invest',
    '⚔️',
    'Pelajari semua topik pilihanmu minggu ini',
    'Cek di halaman Belajar & review.',
  ),
};

const _budgetCategoryMap = <String, String>{
  'spend_leak:food': 'Makanan',
  'spend_leak:online': 'Belanja',
  'spend_leak:hangout': 'Hiburan',
  'spend_leak:transport': 'Transport',
  'spend_leak:subs': 'Tagihan',
  'pain:obligations': 'Tagihan',
  'goal:debt': 'Cicilan',
  'goal:save': 'Tabungan',
  'goal:reserve': 'Dana Darurat',
};

const _saveLabels = {
  'gadget': 'Gadget',
  'trip': 'Liburan',
  'wedding': 'Nikah',
  'home': 'DP rumah',
  'edu': 'Pendidikan',
  'vehicle': 'Kendaraan',
};
const _debtLabels = {
  'cc': 'Kartu kredit',
  'paylater': 'Paylater',
  'pinjol': 'Pinjol',
  'bank': 'Cicilan bank',
  'personal': 'Pinjaman pribadi',
};

class PersonalPlan {
  final String goal;
  final List<PersonalQuest> daily;
  final PersonalQuest? weeklyChallenge;
  final String? goalTitle;
  final DateTime? goalDeadline;
  final List<String> budgetCategories;
  final List<String> lessonOrder;
  final List<InvestTopic> topics;
  final bool wantsReminder;

  const PersonalPlan._({
    required this.goal,
    required this.daily,
    required this.weeklyChallenge,
    required this.goalTitle,
    required this.goalDeadline,
    required this.budgetCategories,
    required this.lessonOrder,
    required this.topics,
    required this.wantsReminder,
  });

  static int questCount(String? intensity) => switch (intensity) {
    'standard' => 3,
    'hardcore' => 5,
    _ => 1,
  };

  factory PersonalPlan.fromAnswers(
    Map<String, String> answers,
    DateTime today,
  ) {
    final a = visibleAnswers(answers);
    List<String> picked(String id) => a[id]?.split(',') ?? const [];
    final goal = primaryGoal(a) ?? 'spending';

    // Specific quests first, then goal-level and pain-point quests.
    final keys = [
      for (final id in [
        'spend_leak',
        'tracking',
        'reserve_for',
        'debt_status',
        'debt_type',
        'save_habit',
        'literacy',
      ])
        for (final p in picked(id)) '$id:$p',
    ];
    final pool = <String, PersonalQuest>{};
    for (final k in keys) {
      final q = _questsByOption[k];
      if (q != null) pool[q.id] = q;
    }
    final gq = _goalQuests[goal];
    if (gq != null) pool[gq.id] = gq;
    for (final t in investTopics) {
      if (picked('invest_interest').contains(t.id)) {
        pool['topic_${t.id}'] = PersonalQuest(
          'topic_${t.id}',
          '📚',
          'Baca pengenalan ${t.title}',
          'Ada di halaman Belajar & review. Bukan rekomendasi produk.',
        );
      }
    }
    for (final o in picked('pain')) {
      final q = _questsByOption['pain:$o'];
      if (q != null) pool[q.id] = q;
    }

    // Rotate daily so the same answers don't give the same list every day.
    final rest = pool.values.toList();
    final day = Dates.daysBetween(DateTime(2024, 1, 1), today);
    final shift = rest.isEmpty
        ? 0
        : day % rest.length; // Dart % is floorMod for positive divisors
    final rotated = [...rest.skip(shift), ...rest.take(shift)];
    final daily = [
      _logQuest,
      ...rotated,
      ..._generalQuests,
    ].take(questCount(a['intensity'])).toList();

    final years = switch (a['horizon']) {
      'lt1' => 1,
      '1to3' => 3,
      '3to5' => 5,
      _ => null,
    };
    final saveFor = picked(
      'save_for',
    ).map((e) => _saveLabels[e]).whereType<String>().toList();
    final debts = picked(
      'debt_type',
    ).map((e) => _debtLabels[e]).whereType<String>().toList();
    final goalTitle = switch (goal) {
      'reserve' => 'Dana darurat',
      'debt' =>
        debts.isEmpty ? 'Lunas semua utang' : 'Lunas: ${debts.join(', ')}',
      'save' =>
        saveFor.isEmpty
            ? 'Tabungan pertamaku'
            : 'Tabungan: ${saveFor.join(', ')}',
      _ => null,
    };

    final categories = <String>{};
    for (final id in ['spend_leak', 'pain']) {
      for (final o in picked(id)) {
        final c = _budgetCategoryMap['$id:$o'];
        if (c != null) categories.add(c);
      }
    }
    final gc = _budgetCategoryMap['goal:$goal'];
    if (gc != null) categories.add(gc);

    final profile = RiskProfile.fromAnswers(a);
    final lessonOrder = <String>{};
    if (profile.learningTrack == 'stabilize') lessonOrder.add('cashflow');
    if (profile.learningTrack == 'foundation') lessonOrder.add('reserve');
    lessonOrder.addAll(switch (goal) {
      'debt' => ['debt', 'cashflow'],
      'save' => ['saving', 'reserve'],
      'reserve' => ['reserve', 'saving'],
      'invest' => ['risk', 'reserve'],
      _ => ['cashflow', 'saving'],
    });

    final interests = picked('invest_interest');
    return PersonalPlan._(
      goal: goal,
      daily: daily,
      weeklyChallenge: a['style'] == 'challenge'
          ? _weeklyChallenges[goal]
          : null,
      goalTitle: goalTitle,
      goalDeadline: (years == null || goalTitle == null)
          ? null
          : DateTime(today.year + years, today.month, today.day),
      budgetCategories: categories.toList(),
      lessonOrder: lessonOrder.toList(),
      topics: investTopics
          .where(
            (t) => interests.contains(t.id) || interests.contains('unsure'),
          )
          .toList(),
      wantsReminder:
          a['reminder'] == 'choose' || picked('pain').contains('forget'),
    );
  }
}
