import 'api_error.dart';

/// What the user reads for each error code (Indonesian). Never the server message. This is the default text behind the
/// localisation key `api.error.<CODE>`; a test checks that every code has one and that none leaks internals.
String apiErrorText(ApiErrorCode code) => switch (code) {
  ApiErrorCode.unauthenticated =>
    'Sesi berakhir. Masuk lagi untuk melanjutkan.',
  ApiErrorCode.keyRequired || ApiErrorCode.keyReused =>
    'Terjadi kesalahan di aplikasi. Coba ulangi dari awal.',
  ApiErrorCode.kindUnsupported => 'Jenis catatan ini belum didukung.',
  ApiErrorCode.amountInvalid =>
    'Jumlah harus lebih dari nol, maksimal dua desimal, dan tidak terlalu besar.',
  ApiErrorCode.dateOutOfRange => 'Tanggal di luar rentang yang diterima.',
  ApiErrorCode.accountNotFound ||
  ApiErrorCode.sourceAccountNotFound ||
  ApiErrorCode.destAccountNotFound => 'Rekening tidak ditemukan. Pilih ulang.',
  ApiErrorCode.originalRequired => 'Pilih transaksi yang ingin dikembalikan.',
  ApiErrorCode.originalNotFound ||
  ApiErrorCode.transactionNotFound => 'Transaksi tidak ditemukan.',
  ApiErrorCode.originalVoided => 'Transaksi asal sudah dibatalkan.',
  ApiErrorCode.linkNotAllowed || ApiErrorCode.sourceNotAllowed =>
    'Isian ini tidak berlaku untuk jenis catatan tersebut.',
  ApiErrorCode.directionRequired => 'Pilih uang masuk atau uang keluar.',
  ApiErrorCode.transferSameAccount => 'Pilih dua rekening yang berbeda.',
  ApiErrorCode.transferScope =>
    'Transfer antara rekening pribadi, bisnis, dan trading belum didukung.',
  ApiErrorCode.transferAmountMismatch =>
    'Jumlah kedua sisi transfer harus sama.',
  ApiErrorCode.transferInvalid => 'Transfer tidak valid.',
  ApiErrorCode.fxRequired =>
    'Transfer beda mata uang perlu jumlah diterima, kurs, tanggal kurs, dan sumber kurs.',
  ApiErrorCode.currencyMismatch => 'Mata uang tidak sama dengan rekening.',
  ApiErrorCode.refundTargetInvalid =>
    'Hanya pengeluaran yang bisa dikembalikan (refund).',
  ApiErrorCode.reversalInvalid =>
    'Pembatalan harus berlawanan arah, di rekening yang sama.',
  ApiErrorCode.refundExceedsOriginal =>
    'Total refund melebihi jumlah transaksi asal.',
  ApiErrorCode.legacyVoid => 'Catatan lama dihapus, bukan dibatalkan.',
  ApiErrorCode.voidBlockedByLinks =>
    'Batalkan dulu refund yang terkait dengan transaksi ini.',
  ApiErrorCode.voidedImmutable =>
    'Transaksi yang sudah dibatalkan tidak bisa diubah.',
  ApiErrorCode.immutable =>
    'Jenis, arah, dan keterkaitan transaksi tidak bisa diubah.',
  ApiErrorCode.accountLocked =>
    'Jenis dan mata uang rekening tidak bisa diubah setelah ada transaksi.',
  ApiErrorCode.batchTooLarge =>
    'Terlalu banyak sekaligus. Coba lagi, aplikasi akan mengirim bertahap.',
  ApiErrorCode.accountInvalid =>
    'Data rekening tidak valid. Periksa nama dan jenisnya.',
  ApiErrorCode.textTooLong => 'Teks terlalu panjang.',
  ApiErrorCode.stale => 'Data sudah berubah. Muat ulang lalu coba lagi.',
  ApiErrorCode.forbidden => 'Kamu tidak punya izin untuk ini.',
  ApiErrorCode.notFound => 'Data tidak ditemukan.',
  ApiErrorCode.conflict => 'Data yang sama sudah ada.',
  ApiErrorCode.invalidReference => 'Data yang dirujuk tidak ditemukan.',
  ApiErrorCode.ruleViolation ||
  ApiErrorCode.validationFailed => 'Isian belum memenuhi aturan. Periksa lagi.',
  ApiErrorCode.rateLimited =>
    'Terlalu banyak permintaan. Tunggu sebentar lalu coba lagi.',
  ApiErrorCode.networkUnavailable =>
    'Tidak ada koneksi internet. Periksa koneksimu lalu coba lagi.',
  ApiErrorCode.timeout => 'Permintaan terlalu lama. Coba lagi.',
  ApiErrorCode.serverError =>
    'Server sedang bermasalah. Coba lagi sebentar lagi.',
  ApiErrorCode.unknown => 'Terjadi kesalahan. Coba lagi.',
};
