enum TxKind {
  expense('Pengeluaran'),
  income('Pemasukan'),
  transfer('Transfer'),
  refund('Refund'),
  unknown('Belum jelas');

  final String label;
  const TxKind(this.label);
}

/// Spec category → the app's existing (Indonesian) category names.
enum ImportCategory {
  food('Food & Dining', 'Makanan'),
  transport('Transportation', 'Transport'),
  shopping('Shopping', 'Belanja'),
  bills('Bills & Utilities', 'Tagihan'),
  housing('Housing', 'Tempat Tinggal'),
  health('Health', 'Kesehatan'),
  education('Education', 'Pendidikan'),
  entertainment('Entertainment', 'Hiburan'),
  subscription('Subscription', 'Langganan'),
  personalCare('Personal Care', 'Perawatan Diri'),
  business('Business', 'Bisnis'),
  investment('Investment', 'Investasi'),
  fees('Fees & Charges', 'Biaya Admin'),
  transfer('Transfer', 'Transfer'),
  income('Income', 'Pemasukan'),
  other('Other', 'Lainnya');

  final String label;
  final String appName;
  const ImportCategory(this.label, this.appName);
}

const List<(ImportCategory, List<String>)> _categoryKeywords = [
  (
    ImportCategory.fees,
    [
      'biaya adm',
      'biaya admin',
      'admin fee',
      'biaya transfer',
      'biaya trf',
      'fee',
      'materai',
      'pajak',
      'tax',
      'provisi',
      'charge',
      'denda',
    ],
  ),
  (
    ImportCategory.subscription,
    [
      'netflix',
      'spotify',
      'youtube premium',
      'disney',
      'vidio',
      'google storage',
      'icloud',
      'apple.com',
      'langganan',
      'subscription',
      'canva',
      'chatgpt',
      'openai',
    ],
  ),
  (
    ImportCategory.food,
    [
      'warung',
      'resto',
      'restaurant',
      'rumah makan',
      'makan',
      'cafe',
      'kafe',
      'coffee',
      'kopi',
      'starbucks',
      'janji jiwa',
      'kfc',
      'mcd',
      'mcdonald',
      'burger',
      'pizza',
      'bakso',
      'sate',
      'nasi',
      'gofood',
      'grabfood',
      'shopeefood',
      'bakery',
      'roti',
      'food',
      'dining',
      'mie',
      'ayam',
      'seafood',
      'chatime',
      'mixue',
      'indomaret point',
    ],
  ),
  (
    ImportCategory.transport,
    [
      'gojek',
      'goride',
      'gocar',
      'grab',
      'grabcar',
      'maxim',
      'uber',
      'taxi',
      'taksi',
      'bluebird',
      'krl',
      'mrt',
      'lrt',
      'transjakarta',
      'kai',
      'tiket kereta',
      'pertamina',
      'shell',
      'spbu',
      'bensin',
      'bbm',
      'parkir',
      'parking',
      'tol',
      'e-toll',
      'flazz',
      'traveloka flight',
      'garuda',
      'lion air',
      'citilink',
      'airasia',
    ],
  ),
  (
    ImportCategory.bills,
    [
      'pln',
      'listrik',
      'token',
      'pdam',
      'air minum',
      'telkom',
      'indihome',
      'internet',
      'wifi',
      'pulsa',
      'paket data',
      'telkomsel',
      'xl axiata',
      'indosat',
      'smartfren',
      'bpjs',
      'tagihan',
      'bill',
      'postpaid',
      'first media',
      'biznet',
      'myrepublic',
    ],
  ),
  (
    ImportCategory.housing,
    [
      'sewa',
      'kos',
      'kost',
      'kontrakan',
      'rent',
      'apartemen',
      'ipl',
      'maintenance fee',
      'kpr',
    ],
  ),
  (
    ImportCategory.health,
    [
      'apotek',
      'apotik',
      'pharmacy',
      'kimia farma',
      'guardian',
      'klinik',
      'rumah sakit',
      'hospital',
      'dokter',
      'halodoc',
      'alodokter',
      'lab ',
      'obat',
    ],
  ),
  (
    ImportCategory.education,
    [
      'sekolah',
      'kampus',
      'universitas',
      'kuliah',
      'spp',
      'ukt',
      'kursus',
      'course',
      'udemy',
      'coursera',
      'buku',
      'gramedia',
      'pendidikan',
      'les ',
    ],
  ),
  (
    ImportCategory.entertainment,
    [
      'bioskop',
      'cinema',
      'xxi',
      'cgv',
      'cinepolis',
      'game',
      'steam',
      'playstation',
      'konser',
      'concert',
      'tiket.com event',
      'karaoke',
      'timezone',
      'hiburan',
    ],
  ),
  (
    ImportCategory.personalCare,
    [
      'salon',
      'barber',
      'barbershop',
      'spa',
      'skincare',
      'sociolla',
      'kosmetik',
      'laundry',
      'potong rambut',
    ],
  ),
  (
    ImportCategory.shopping,
    [
      'tokopedia',
      'shopee',
      'lazada',
      'blibli',
      'bukalapak',
      'tiktok shop',
      'zalora',
      'alfamart',
      'indomaret',
      'superindo',
      'hypermart',
      'transmart',
      'lotte',
      'ikea',
      'ace hardware',
      'uniqlo',
      'h&m',
      'zara',
      'belanja',
      'mall',
      'store',
      'toko',
      'market',
    ],
  ),
  (
    ImportCategory.investment,
    [
      'bibit',
      'ajaib',
      'stockbit',
      'pluang',
      'bareksa',
      'tanamduit',
      'reksadana',
      'reksa dana',
      'saham',
      'sekuritas',
      'indodax',
      'tokocrypto',
      'pintu',
      'emas',
      'antam',
      'investasi',
    ],
  ),
  (
    ImportCategory.business,
    ['supplier', 'vendor', 'invoice', 'modal usaha', 'bisnis'],
  ),
];

const _incomeWords = [
  'gaji',
  'salary',
  'payroll',
  'honor',
  'upah',
  'bonus',
  'thr',
  'insentif',
  'komisi',
  'bunga',
  'interest',
  'jasa giro',
  'dividen',
  'dividend',
  'cashback',
  'setoran tunai',
  'setor tunai',
  'pendapatan',
  'penjualan',
  'income',
];
const _refundWords = [
  'refund',
  'pengembalian dana',
  'pengembalian',
  'reversal',
  'reversed',
  'batal',
  'void',
  'chargeback',
];
const _transferWords = [
  'transfer',
  'trf',
  'trsf',
  'tf ',
  'pindah buku',
  'pemindahbukuan',
  'overbooking',
  'top up',
  'topup',
  'top-up',
  'isi saldo',
  'tarik tunai',
  'penarikan tunai',
  'atm',
  'bi-fast',
  'bifast',
  'rtgs',
  'skn',
  'kliring',
];

final RegExp _noisePrefixes = RegExp(
  r'^(qris|qr|pos|edc|debit|pembelian|purchase|belanja|pembayaran|payment|trsf e-banking|trf e-banking|e-banking|m-banking|mbanking|kartu debit|db|cr|transaksi|trx|merchant)\b[\s:/\-]*',
  caseSensitive: false,
);

String _capitalize(String w) {
  final l = w.toLowerCase();
  return l.isEmpty ? l : l[0].toUpperCase() + l.substring(1);
}

/// Rough merchant name from a bank description ("QRIS WARUNG BALI 12345" → "Warung Bali").
String? extractMerchant(String description) {
  var s = description.trim();
  for (var i = 0; i < 3; i++) {
    s = s.replaceFirst(_noisePrefixes, '').trim();
  }
  s = s
      .replaceAll(RegExp(r'\b\d{4,}\b'), ' ')
      .replaceAll(RegExp(r'[*#|_]+'), ' ')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();
  final words = s
      .split(' ')
      .where(
        (w) => w.runes.any(
          (r) =>
              String.fromCharCode(r).toLowerCase() !=
              String.fromCharCode(r).toUpperCase(),
        ),
      )
      .take(3)
      .toList();
  if (words.isEmpty) return null;
  return words.map(_capitalize).join(' ');
}

/// Lowercase letters only, for duplicate matching and correction memory keys.
String normalizeDescription(String s) => s
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z ]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// [category] is an app category name (custom categories from corrections are kept as-is).
class Classification {
  final TxKind kind;
  final String category;
  final double confidence;
  final List<String> reasons;
  const Classification(this.kind, this.category, this.confidence, this.reasons);
}

/// Decides type and category from description, amount direction and the user's own accounts —
/// never from the debit/credit word alone. [memory] holds the user's earlier corrections
/// (normalized merchant → category app name) and wins over keywords.
Classification classify(
  String description,
  int direction, {
  List<String> ownAccounts = const [],
  Map<String, String> memory = const {},
  String? explicitType,
}) {
  final d = ' ${description.toLowerCase()} ';
  final reasons = <String>[];
  var confidence = 0.0;

  final explicit = explicitType?.toLowerCase().trim();
  final isRefund = _refundWords.any(d.contains);
  String? transferHit;
  for (final w in _transferWords) {
    if (d.contains(w)) {
      transferHit = w;
      break;
    }
  }
  String? ownHit;
  for (final a in ownAccounts) {
    if (a.length >= 3 && d.contains(a.toLowerCase())) {
      ownHit = a;
      break;
    }
  }
  final incomeHit = _incomeWords.any(d.contains);

  TxKind kind;
  if (isRefund && direction >= 0) {
    kind = TxKind.refund;
    confidence += 0.35;
  } else if (explicit == 'transfer' || explicit == 'pindah') {
    kind = TxKind.transfer;
    confidence += 0.4;
  } else if (transferHit != null && ownHit != null) {
    kind = TxKind.transfer;
    confidence += 0.4;
    reasons.add('Ke/dari rekening milikmu ($ownHit)');
  } else if (transferHit != null && incomeHit) {
    kind = TxKind.income;
    confidence += 0.3;
  } else if (transferHit != null) {
    // Transfer to/from someone unknown: could be a payment or a move between own accounts.
    reasons.add('Transfer — tujuan belum diketahui');
    kind = direction == -1
        ? TxKind.expense
        : (direction == 1 ? TxKind.income : TxKind.unknown);
    confidence += 0.1;
  } else if (const {
    'income',
    'pemasukan',
    'masuk',
    'cr',
    'credit',
    'kredit',
    'k',
  }.contains(explicit)) {
    kind = TxKind.income;
    confidence += 0.4;
  } else if (const {
    'expense',
    'pengeluaran',
    'keluar',
    'db',
    'debit',
    'debet',
    'd',
  }.contains(explicit)) {
    kind = TxKind.expense;
    confidence += 0.4;
  } else if (direction == 1) {
    kind = TxKind.income;
    confidence += incomeHit ? 0.4 : 0.3;
  } else if (direction == -1) {
    kind = TxKind.expense;
    confidence += 0.35;
  } else if (incomeHit) {
    kind = TxKind.income;
    confidence += 0.25;
    reasons.add('Arah dana tidak tertulis, ditebak dari kata kunci');
  } else {
    kind = TxKind.unknown;
    reasons.add('Arah dana (masuk/keluar) tidak diketahui');
  }

  final mk = extractMerchant(description);
  final merchantKey = mk == null ? null : normalizeDescription(mk);
  String? remembered = merchantKey == null ? null : memory[merchantKey];
  if (remembered == null) {
    final norm = normalizeDescription(description);
    for (final e in memory.entries) {
      if (e.key.length >= 4 && norm.contains(e.key)) {
        remembered = e.value;
        break;
      }
    }
  }
  String category;
  if (kind == TxKind.transfer) {
    category = ImportCategory.transfer.appName;
  } else if (kind == TxKind.refund) {
    category = 'Refund';
  } else if (kind == TxKind.income) {
    category =
        remembered ??
        ((d.contains('gaji') || d.contains('salary') || d.contains('payroll'))
            ? 'Gaji'
            : ((d.contains('bonus') || d.contains('thr'))
                  ? 'Bonus'
                  : ImportCategory.income.appName));
  } else if (remembered != null) {
    category = remembered;
    confidence += 0.3;
    reasons.add('Dari koreksimu sebelumnya');
  } else {
    String? hit;
    for (final (cat, words) in _categoryKeywords) {
      if (words.any(d.contains)) {
        hit = cat.appName;
        confidence += 0.25;
        break;
      }
    }
    if (hit == null) {
      reasons.add('Kategori belum jelas');
      hit = ImportCategory.other.appName;
    }
    category = hit;
  }
  if (kind == TxKind.income || kind == TxKind.transfer) confidence += 0.15;
  return Classification(kind, category, confidence.clamp(0.0, 0.6), reasons);
}
