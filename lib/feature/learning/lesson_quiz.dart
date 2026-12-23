class QuizOption {
  final String text;
  final bool correct;
  final String feedback;
  const QuizOption(this.text, this.correct, this.feedback);
}

class Lesson {
  final String id;
  final String title;
  final String body;
  final String scenario;
  final List<QuizOption> options;

  Lesson(this.id, this.title, this.body, this.scenario, this.options) {
    if (options.where((o) => o.correct).length != 1) {
      throw ArgumentError('lesson $id needs exactly one correct option');
    }
  }
}

/// Server contract: `complete_finance_activity(p_activity, p_answer boolean)` accepts the lesson once the
/// boolean is `false` (the client has always sent only `false`; `true` was blocked locally). The UI keeps
/// that payload and maps the *chosen option* to it: only the correct option reaches the server (as `false`),
/// a wrong option is feedback only and never calls the backend or grants XP.
class LessonQuiz {
  LessonQuiz._();

  static const bool serverAcceptedAnswer = false;

  /// The payload to send for [option], or null when nothing may be sent (wrong answer).
  static bool? payloadFor(QuizOption option) =>
      option.correct ? serverAcceptedAnswer : null;

  /// Activity ids already rewarded (reward events use the lesson id as `reason`).
  static Set<String> completedIds(Iterable<String?> reasons) =>
      lessons.map((l) => l.id).where(reasons.contains).toSet();
}

final List<Lesson> lessons = [
  Lesson(
    'cashflow',
    'Kenali arus kas',
    'Pendapatan dan pengeluaran dicatat saat benar-benar terjadi. Saldo awal dan transfer antar dompet bukan pendapatan baru. Review tanpa transaksi juga bermakna.',
    'Kamu memindahkan Rp500.000 dari rekening bank ke dompet digital. Bagaimana mencatatnya?',
    const [
      QuizOption(
        'Pendapatan baru Rp500.000',
        false,
        'Uangnya hanya pindah tempat, jadi total uangmu tidak bertambah.',
      ),
      QuizOption(
        'Transfer antar dompet, bukan pendapatan',
        true,
        'Tepat. Transfer antar dompet tidak mengubah total uangmu.',
      ),
      QuizOption(
        'Pengeluaran Rp500.000',
        false,
        'Uangnya tidak keluar dari milikmu, hanya berpindah dompet.',
      ),
    ],
  ),
  Lesson(
    'reserve',
    'Dana darurat itu buat apa',
    'Petakan kebutuhan pokok dan kewajiban terlebih dahulu. Cadangan membantu menghadapi kejadian mendadak. Rencanakan sesuai keadaan sendiri, tidak perlu meniru nominal orang lain.',
    'Temanmu bilang dana daruratnya Rp30 juta, jadi kamu harus punya sebanyak itu juga. Tanggapan yang paling tepat?',
    const [
      QuizOption(
        'Hitung dari kebutuhan pokok dan kewajibanku sendiri',
        true,
        'Tepat. Angka yang cocok tergantung pengeluaran dan tanggunganmu.',
      ),
      QuizOption(
        'Ikuti nominal temanku supaya aman',
        false,
        'Keadaan tiap orang berbeda; nominal orang lain bisa terlalu besar atau kurang.',
      ),
      QuizOption(
        'Tidak usah punya cadangan sampai ada keadaan darurat',
        false,
        'Cadangan justru berguna sebelum kejadian mendadak datang.',
      ),
    ],
  ),
  Lesson(
    'risk',
    'Risiko & Diversifikasi',
    'Potensi hasil tinggi tetap memiliki risiko. Diversifikasi tidak menghapus seluruh risiko. Kenyamanan berbeda dari kemampuan menanggung kerugian. Materi ini bukan rekomendasi investasi.',
    'Seseorang menjanjikan hasil tinggi "pasti untung" asal uangmu disebar ke beberapa produk. Apa yang benar?',
    const [
      QuizOption(
        'Disebar ke banyak produk berarti risiko hilang',
        false,
        'Diversifikasi mengurangi sebagian risiko, tidak menghilangkannya.',
      ),
      QuizOption(
        'Kalau aku nyaman, pasti aku sanggup menanggung rugi',
        false,
        'Rasa nyaman berbeda dari kemampuan menanggung kerugian.',
      ),
      QuizOption(
        'Janji "pasti untung" patut dicurigai, risiko tetap ada',
        true,
        'Tepat. Tidak ada investasi tanpa risiko, dan diversifikasi tidak menghapusnya.',
      ),
    ],
  ),
  Lesson(
    'debt',
    'Strategi melunasi utang',
    'Mulai dari daftar semua utang: sisa, cicilan, bunga, dan jatuh tempo. Dua cara umum: lunasi yang bunganya paling tinggi dulu, atau yang sisanya paling kecil dulu biar cepat terasa progresnya. Tetap bayar minimum di semua utang supaya nggak kena denda. Kalau sudah menunggak, segera hubungi pemberi pinjaman untuk tanya keringanan.',
    'Kamu punya tiga utang dan ingin melunasi satu dulu dengan cepat. Langkah yang aman?',
    const [
      QuizOption(
        'Bayar minimum di semua utang, lebihnya untuk satu utang pilihan',
        true,
        'Tepat. Pembayaran minimum menjaga kamu dari denda.',
      ),
      QuizOption(
        'Berhenti bayar dua utang lain sampai satu lunas',
        false,
        'Menunggak bisa menambah denda dan bunga, serta merusak riwayat kreditmu.',
      ),
      QuizOption(
        'Abaikan semua sampai ada uang besar',
        false,
        'Utang yang dibiarkan biasanya makin membesar. Mulai dari daftar dan bayar minimum.',
      ),
    ],
  ),
  Lesson(
    'saving',
    'Nabung pakai target',
    'Target yang jelas punya nama, perkiraan nominal, dan tanggal. Sisihkan di awal saat uang masuk, bukan dari sisa. Pisahkan dompet atau rekeningnya biar nggak ikut terpakai. Kecil tapi rutin biasanya lebih kuat daripada besar tapi sesekali.',
    'Gajimu masuk tanggal 25 dan biasanya habis sebelum akhir bulan. Cara menabung yang paling realistis?',
    const [
      QuizOption(
        'Menabung dari sisa di akhir bulan',
        false,
        'Sering tidak ada sisa. Sisihkan dulu, baru pakai sisanya.',
      ),
      QuizOption(
        'Menunggu gaji naik baru mulai',
        false,
        'Kebiasaan lebih mudah dibangun dari nominal kecil sekarang.',
      ),
      QuizOption(
        'Sisihkan nominal kecil di awal, di dompet terpisah',
        true,
        'Tepat. Kecil tapi rutin, dan terpisah supaya tidak ikut terpakai.',
      ),
    ],
  ),
];
