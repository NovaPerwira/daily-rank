"""UML activity diagrams (swimlanes) for Daily Rank. DFDs are added in the second half of this module."""
from lr_uml import activity

S, A, D, E = "start", "action", "decision", "end"


def a1_registrasi():
    lanes = ["Pengguna", "Aplikasi", "Server (Supabase)"]
    n = {"s": (0, 0, S, ""), "u1": (0, 1, A, "Buka aplikasi pertama kali"), "a1": (1, 2, A, "Tampilkan welcome 3 slide"),
         "u2": (0, 3, A, "Jawab assessment 11 soal (boleh dilewati)"), "a2": (1, 4, A, "Hitung skor dan persona (lokal). Simpan draf 7 hari"),
         "u3": (0, 5, A, "Pilih email, Google, atau wallet"), "s1": (2, 6, A, "Verifikasi kredensial, OAuth, atau tanda tangan SIWE"),
         "d1": (2, 7, D, "Berhasil?"), "a3": (1, 7, A, "Tampilkan pesan galat"),
         "s2": (2, 8, A, "Buat sesi dan profil. Sinkron draf assessment (idempoten)"), "a4": (1, 9, A, "Tampilkan setup 4 langkah"),
         "u4": (0, 10, A, "Isi atau lewati tiap langkah"), "s3": (2, 11, A, "Simpan rekening, tujuan, budget, pengingat (boleh kosong)"),
         "a5": (1, 12, A, "Tampilkan Beranda (kondisi kosong yang jujur)"), "e": (1, 13, E, "")}
    ed = [("s", "u1"), ("u1", "a1"), ("a1", "u2"), ("u2", "a2"), ("a2", "u3"), ("u3", "s1"), ("s1", "d1"), ("d1", "s2", "Ya"), ("d1", "a3", "Tidak"), ("a3", "u3"),
          ("s2", "a4"), ("a4", "u4"), ("u4", "s3"), ("s3", "a5"), ("a5", "e")]
    return activity("Activity · Registrasi dan setup awal", "Assessment dulu, lalu akun, lalu setup yang semuanya boleh dilewati.", lanes, n, ed, lane_w=340)


def a2_catat_cepat():
    lanes = ["Pengguna", "Aplikasi", "Server (Supabase)"]
    n = {"s": (0, 0, S, ""), "u1": (0, 1, A, "Ketuk tombol +"), "u2": (0, 2, A, "Isi jumlah, akun, kategori (pengeluaran, pemasukan, transfer)"),
         "a1": (1, 3, A, "Validasi di klien"), "d1": (1, 4, D, "Valid?"), "a2": (1, 5, A, "Buat kunci idempoten, kirim create_transaction"),
         "s1": (2, 6, A, "Validasi di server. Tulis transaksi + audit (satu transaksi DB)"), "d2": (2, 7, D, "Kunci sudah dipakai?"),
         "s2": (1, 7, A, "Kembalikan hasil pertama (tanpa duplikat)"), "s3": (2, 8, A, "Simpan. Beri XP sekali per kejadian"),
         "a3": (1, 9, A, "Snackbar + Urungkan. Toast XP kecil"), "u3": (0, 10, A, "Lihat transaksi tersimpan"), "e": (0, 11, E, "")}
    ed = [("s", "u1"), ("u1", "u2"), ("u2", "a1"), ("a1", "d1"), ("d1", "a2", "Ya"), ("d1", "u2", "Tidak", "L"), ("a2", "s1"), ("s1", "d2"), ("d2", "s2", "Ya"),
          ("d2", "s3", "Tidak"), ("s2", "a3"), ("s3", "a3"), ("a3", "u3"), ("u3", "e")]
    return activity("Activity · Catat transaksi cepat", "Dua ketukan, tapi aman dari hitung ganda saat jaringan buruk.", lanes, n, ed, lane_w=340)


def a3_notifikasi():
    lanes = ["Pengguna", "Aplikasi (di perangkat, Android)"]
    n = {"s": (0, 0, S, ""), "a1": (0, 1, A, "Nyalakan saklar Tangkap dari notifikasi"), "a2": (0, 2, A, "Izinkan akses notifikasi di pengaturan Android"),
         "b1": (1, 3, A, "Notifikasi bank atau e-wallet masuk"), "d1": (1, 4, D, "Saklar aktif?"), "e1": (1, 4, E, "", 215),
         "d2": (1, 5, D, "Kategori sumber aktif?"), "e2": (1, 5, E, "", 215),
         "b2": (1, 6, A, "Ekstrak jumlah, tanggal, jenis. Buang teks mentah"), "d3": (1, 7, D, "Format dikenali?"), "d4": (1, 8, D, "Duplikat?"),
         "d5": (1, 9, D, "Mode & keyakinan cukup?"), "b3": (1, 10, A, "Catat ke buku besar (Tercatat)", -105), "e4": (1, 12, E, "", -105),
         "q": (1, 11, A, "Antrean tinjauan (dengan alasan)", 135), "u1": (0, 12, A, "Tinjau: terima, ubah, atau tolak"), "e3": (0, 13, E, "")}
    ed = [("s", "a1"), ("a1", "a2"), ("a2", "b1"), ("b1", "d1"), ("d1", "d2", "Ya"), ("d1", "e1", "Tidak: dilewati", "side"), ("d2", "b2", "Ya"),
          ("d2", "e2", "Tidak: diabaikan", "side"), ("b2", "d3"), ("d3", "d4", "Ya"), ("d3", "q", "Tidak", "L"), ("d4", "d5", "Tidak"), ("d4", "q", "Ya", "L"),
          ("d5", "b3", "Ya", "L"), ("d5", "q", "Tidak", "L"), ("b3", "e4"), ("q", "u1"), ("u1", "e3")]
    return activity("Activity · Pencatatan otomatis dari notifikasi (bisa dinonaktifkan)", "Saklar mati = tidak ada yang dibaca. Data lama tetap. Catat manual selalu tersedia.",
                    lanes, n, ed, lane_w=470)


def a4_impor():
    lanes = ["Pengguna", "Aplikasi", "Server (Supabase)"]
    n = {"s": (0, 0, S, ""), "u1": (0, 1, A, "Pilih impor: pilih sumber atau tempel teks"), "a1": (1, 2, A, "Deteksi format"), "d1": (1, 3, D, "Format didukung?"),
         "e1": (1, 3, E, "", 130), "a2": (1, 4, A, "Pratinjau: baru, perlu ditinjau, error + nomor baris"), "u2": (0, 5, A, "Jawab pertanyaan, lalu konfirmasi"),
         "s1": (2, 6, A, "Cek hash tiap baris"), "d2": (2, 7, D, "Sudah ada?"), "a3": (1, 7, A, "Tampilkan: 0 baru, N sudah ada"),
         "s2": (2, 8, A, "Simpan transaksi + batch impor. Baris ragu ke antrean"), "a4": (1, 9, A, "Ringkasan batch + tombol Urungkan impor"),
         "u3": (0, 10, D, "Urungkan?"), "s3": (2, 11, A, "undo_import: batalkan semua transaksi batch"), "e2": (0, 11, E, ""), "e3": (2, 12, E, "")}
    ed = [("s", "u1"), ("u1", "a1"), ("a1", "d1"), ("d1", "a2", "Ya"), ("d1", "e1", "Tidak: Format belum didukung", "side"), ("a2", "u2"), ("u2", "s1"), ("s1", "d2"),
          ("d2", "a3", "Ya", "side"), ("d2", "s2", "Tidak"), ("a3", "a4"), ("s2", "a4"), ("a4", "u3"), ("u3", "s3", "Ya", "L"), ("u3", "e2", "Tidak"), ("s3", "e3")]
    return activity("Activity · Impor file dengan pelacakan ke buku besar", "Impor ulang aman. Setiap impor bisa diurungkan sebagai satu batch.", lanes, n, ed, lane_w=340)


def a5_web3():
    lanes = ["Pengguna", "Aplikasi", "Server (Edge Function web3-sync)"]
    n = {"s": (0, 0, S, ""), "u1": (0, 1, A, "Masuk dengan wallet"), "u2": (0, 2, A, "Tanda tangani pesan SIWE (gratis, tanpa gas)"),
         "s1": (2, 3, A, "Verifikasi tanda tangan. Buat web3_wallets"), "a1": (1, 4, A, "Picu sinkron saat app aktif (maks. 5 menit sekali). Cron 15 menit"),
         "d1": (2, 5, D, "Pelacakan aktif?"), "e1": (2, 5, E, "", 130), "s2": (2, 6, A, "Ambil riwayat 6 jaringan (30 hari awal, lalu per blok)"),
         "d2": (2, 7, D, "Harga IDR tersedia?"), "s3": (1, 7, A, "Jaringan itu ditunda, dicoba lagi nanti"), "s4": (2, 8, A, "Klasifikasi: masuk, keluar, swap, gas"),
         "s5": (2, 9, A, "Ingest atomik: aktivitas + transaksi + cursor"), "a2": (1, 10, A, "Tampil di Transaksi (label Web3)"),
         "u3": (0, 11, D, "Jeda pelacakan?"), "s6": (2, 12, A, "tracking_enabled = false. Cron melewati wallet"), "e2": (0, 12, E, ""), "e3": (2, 13, E, "")}
    ed = [("s", "u1"), ("u1", "u2"), ("u2", "s1"), ("s1", "a1"), ("a1", "d1"), ("d1", "s2", "Ya"), ("d1", "e1", "Tidak: dilewati", "side"), ("s2", "d2"), ("d2", "s4", "Ya"),
          ("d2", "s3", "Tidak", "side"), ("s4", "s5"), ("s5", "a2"), ("a2", "u3"), ("u3", "s6", "Ya", "L"), ("u3", "e2", "Tidak"), ("s6", "e3")]
    return activity("Activity · Wallet Web3: pelacakan on-chain otomatis", "Hanya alamat terverifikasi. Tanpa harga Rupiah, tidak dicatat (tidak ditebak).", lanes, n, ed, lane_w=340)


def a6_antrean():
    lanes = ["Pengguna", "Aplikasi dan Server"]
    n = {"s": (1, 0, S, ""), "a1": (1, 1, A, "Tampilkan item antrean: kolom ternormalisasi, alasan, sumber"), "u0": (0, 2, A, "Periksa. Ubah kategori atau jumlah bila perlu"),
         "u1": (0, 3, D, "Terima atau tolak?"), "a2": (1, 4, A, "Kirim terima + perubahan (RPC idempoten)", -120), "a3": (1, 4, A, "Simpan hash ditolak (tidak muncul lagi)", 120),
         "a6": (1, 5, A, "Tercatat di buku besar + audit + XP sekali", -120), "e2": (1, 5, E, "", 120), "e1": (1, 6, E, "", -120)}
    ed = [("s", "a1"), ("a1", "u0"), ("u0", "u1"), ("u1", "a2", "Terima"), ("u1", "a3", "Tolak", "L"), ("a2", "a6"), ("a3", "e2"), ("a6", "e1")]
    return activity("Activity · Tinjauan antrean", "Tidak ada yang diterima karena waktu habis. Semua sumber otomatis mendarat di sini.", lanes, n, ed, lane_w=470)


def a7_gamifikasi():
    lanes = ["Aplikasi (klien)", "Server", "Pengguna"]
    n = {"s": (0, 0, S, ""), "a1": (0, 1, A, "Kirim kejadian (catat, tinjau, tabung, belajar) + reward_key"), "d1": (1, 2, D, "Kejadian sehat (aturan server)?"),
         "e1": (1, 2, E, "", 130), "d2": (1, 3, D, "reward_key sudah ada?"), "e2": (1, 3, E, "", 130), "s2": (1, 4, A, "Tulis xp ledger + total (sekali per kejadian)"),
         "s3": (1, 5, A, "Hitung rank dan streak. Perbarui papan peringkat bila opt-in"), "a2": (0, 6, A, "Tampilkan toast XP kecil (bisa ditutup)"), "d3": (0, 7, D, "Naik rank?"),
         "u1": (2, 8, A, "Lihat sheet naik rank (bukan di layar input uang)"), "e3": (0, 8, E, ""), "e4": (2, 9, E, "")}
    ed = [("s", "a1"), ("a1", "d1"), ("d1", "d2", "Ya"), ("d1", "e1", "Tidak: tanpa XP (besar uang, risiko, untung)", "side"), ("d2", "s2", "Tidak"),
          ("d2", "e2", "Ya: tanpa XP ganda", "side"), ("s2", "s3"), ("s3", "a2"), ("a2", "d3"), ("d3", "u1", "Ya", "L"), ("d3", "e3", "Tidak"), ("u1", "e4")]
    return activity("Activity · XP, rank, dan streak (kebiasaan sehat saja)", "XP diberikan server sekali per kejadian. Tidak ada XP untuk besar uang atau risiko.", lanes, n, ed, lane_w=340)


def a8_asisten():
    lanes = ["Pengguna", "Aplikasi", "Server (ai-proxy)"]
    n = {"s": (0, 0, S, ""), "u1": (0, 1, A, "Ajukan pertanyaan tentang uangnya"), "d1": (1, 2, D, "Modul Asisten aktif?"), "e1": (1, 2, E, "", 130),
         "a1": (1, 3, A, "Kirim pertanyaan + periode"), "d2": (2, 4, D, "Kuota harian tersisa?"), "e2": (2, 4, E, "", 130), "d3": (2, 5, D, "Data cukup?"), "e3": (2, 5, E, "", 130),
         "s1": (2, 6, A, "Bangun konteks minimal dari angka server"), "s2": (2, 7, A, "Panggil model. Jawaban + dasar + Tercatat/Perkiraan"),
         "a2": (1, 8, A, "Tampilkan jawaban (+ kartu usulan bila ada)"), "u2": (0, 9, D, "Terapkan usulan?"), "s3": (2, 10, A, "Jalankan lewat RPC biasa (satu langkah undo)"),
         "e4": (0, 10, E, ""), "e5": (2, 11, E, "")}
    ed = [("s", "u1"), ("u1", "d1"), ("d1", "a1", "Ya"), ("d1", "e1", "Tidak: ajak aktifkan di Fitur lanjutan", "side"), ("a1", "d2"), ("d2", "d3", "Ya"),
          ("d2", "e2", "Tidak: tampil jatah kembali 00:00", "side"), ("d3", "s1", "Ya"), ("d3", "e3", "Tidak: tawarkan isi manual", "side"), ("s1", "s2"), ("s2", "a2"), ("a2", "u2"),
          ("u2", "s3", "Ya", "L"), ("u2", "e4", "Tidak"), ("s3", "e5")]
    return activity("Activity · Asisten AI", "Tidak mengubah catatan tanpa konfirmasi. Tidak menjanjikan hasil atau tanggal bebas finansial.", lanes, n, ed, lane_w=340)


ACTIVITIES = [a1_registrasi, a2_catat_cepat, a3_notifikasi, a4_impor, a5_web3, a6_antrean, a7_gamifikasi, a8_asisten]
