# 09 · Blueprint v3 "Tutup Hari" dan DFD — Daily Rank

Status: **DRAFT v0.1 (2026-11-01)**. Ini rancangan yang menerapkan rekomendasi `08-kritik-dan-rekomendasi-fitur.md`. **Keputusan K-7 sampai K-14 di dokumen 08 belum
disetujui pemilik**; seluruh isi di sini bersyarat pada keputusan itu. Dokumen 01 sampai 07 tetap menjadi baseline (v2) sampai keputusan diambil.
Gambar DFD-nya ada di `ux/design-v2/Daily-Rank.figcraft`, halaman **Diagram UML** (tiga diagram bertanda "v3" di bagian paling bawah).

Label: **[Kode]** terbaca di repo · **[Hipotesis]** usulan yang harus diuji · **[Asumsi]** angka pilihan saya.

---

## 1. Fondasi (ringkas)

| Unsur | Isi |
|---|---|
| Masalah | Orang **lupa** dan **malas** mencatat keuangan, lalu berhenti sebelum melihat manfaat |
| Pengguna sasaran | Pekerja muda berponsel Android yang pernah mencoba mencatat dan berhenti **[Hipotesis]**; iOS lewat jalur Bagikan dan impor |
| Janji | "Tutup harimu dalam 10 detik. Sisanya kami bantu." |
| Tujuan akhir pengguna | Financial freedom, dilihat sebagai **tahap** yang bisa dicapai bertahap, bukan satu angka jauh |
| Alat | Gamifikasi yang menghadiahi **hasil** dan konsistensi yang pemaaf |
| Bukan tujuan | Menjadi platform investasi, bisnis, trading, atau Life RPG; hadiah acak; saran investasi |

### Prinsip rancangan
1. **Usaha mendekati nol:** tangkap otomatis, konfirmasi satu ketuk, default pintar.
2. **Hadiah untuk hasil, bukan ketukan:** unit kebiasaan adalah **Hari Tertutup**.
3. **Pemaaf:** streak mingguan, pembeku, pemulihan, mode tenang.
4. **Angka jujur:** Tercatat vs Perkiraan; tahap dihitung dari fakta server.
5. **Personality mengarahkan, tidak menentukan posisi.**
6. **Privasi secara bawaan:** teks notifikasi mentah dibuang; setiap sumber punya saklar; sinkron cloud opt-in.
7. **Satu jalur tulis idempoten** ke buku besar (tidak berubah dari v2).

## 2. Lingkup beta (setelah triase 08 §5)

| Kelompok | Fitur | Status basis |
|---|---|---|
| **Inti** | Tangkap notifikasi (Android), antrean tinjauan, **Tutup Hari**, **Cek saldo**, catat cepat/teks, impor file, buku besar | Sebagian [Kode]; Tutup Hari dan Cek saldo baru |
| **Kebiasaan** | Streak mingguan + pembeku + pemulihan, Rank Kebiasaan, misi hasil, mode tenang | Baru (menggantikan XP per ketukan) |
| **Tujuan** | Tujuan dan alokasi saat gajian, kekayaan bersih, **Tahap Kebebasan 1–6** | Sebagian [Kode] (`fv1`, tujuan); tahap baru |
| **Pemicu** | Pengingat jam tutup hari, gajian, tagihan, widget, menu Bagikan | Baru |
| **Pendukung** | Insight hari ke-3, anggaran otomatis, onboarding 5 soal | Baru |
| **Eksperimen** | Liga kecil, Teman Streak | Setelah inti terbukti |
| **Ditunda** | Web3, Bisnis, Trading, Investasi, avatar dan kosmetik, chat AI | Sembunyikan atau mati bawaan |
| **Dihapus dari lingkup** | Life RPG Pack | Sesuai `docs/app-flow-v2.md` §10 |

## 3. Model "Hari Tertutup"

Sebuah hari (zona waktu pengguna) **tertutup** bila terjadi salah satu **[Hipotesis]**:

| Jenis | Syarat |
|---|---|
| `confirmed` | ≥ 1 item antrean hari itu dikonfirmasi atau diubah |
| `empty` | Pengguna menekan "Tidak ada transaksi hari ini" |
| `balance` | Cek saldo diisi dan selisih terhadap transaksi tercatat dijelaskan atau ditandai (Tunai, Tidak terperinci) |

Aturan: satu baris per pengguna per tanggal (unik); hari tertutup **tidak pernah dihapus**; "interaksi bermakna" berarti bukan tombol massal tanpa membuka daftar
(pagar pengaman terhadap hari tertutup palsu; detail ambang ditetapkan setelah baseline).

### Streak dan pemulihan
- Tujuan mingguan: 5 dari 7 hari tertutup **[Asumsi]**.
- Pembeku otomatis 2 per bulan **[Asumsi]**, tidak bisa dibeli, tidak memakai XP.
- Hilang ≥ 3 hari: layar sambutan kembali, "kamu pernah menutup N hari" (total permanen), tawaran menutup 1 hari untuk memulihkan.

### Dua jalur peringkat
| Jalur | Dihitung dari | Nama |
|---|---|---|
| Rank Kebiasaan | Hari tertutup, tinjauan mingguan, kontribusi tujuan | Mulai, Rutin, Terjaga, Konsisten, Mahir, Panutan |
| Tahap Kebebasan Finansial | Fakta server (`monthly_cashflow`, dana darurat, tingkat menabung, rasio FI) | 1 Tahu, 2 Stabil, 3 Aman, 4 Bertumbuh, 5 Mandiri, 6 Bebas |

Ambang tahap (08 §4.2) adalah **[Asumsi]**. Personality tidak mengubah posisi di kedua jalur; ia mengubah nada, quest yang ditonjolkan, dan liga.

## 4. Arsitektur data dan API (usulan, belum ada di repo)

Prinsip dari `architecture/scale-and-reliability.md` berlaku: `(select auth.uid())` di RLS, indeks `user_id`, angka diturunkan di server, tanpa baca seluruh tabel dari klien.

| Objek | Jenis | Isi | Catatan |
|---|---|---|---|
| `closed_days` | Tabel baru | `user_id`, `day` (date), `kind` (`confirmed`/`empty`/`balance`), `closed_at` | Unik `(user_id, day)`; RLS pemilik; tidak ada DELETE dari klien |
| `user_barriers` | Kolom atau tabel baru | jawaban hambatan, waktu per hari, jam tutup, nada | Bagian dari profil; tanpa data sensitif |
| `close_day(p_day, p_kind)` | RPC baru | Menyisipkan `closed_days` secara idempoten, mengembalikan streak minggu ini | `SECURITY INVOKER`; kunci idempoten per `(user, day)` |
| `streak_status()` | RPC baru | Hari tertutup minggu ini, pembeku tersisa, total permanen | Dibaca Beranda; ringan |
| `balance_check(p_account, p_amount)` | RPC baru | Hitung selisih saldo terhadap transaksi tercatat | Hasil Perkiraan jika data belum lengkap |
| `financial_stage()` | RPC baru | Tahap 1–6 + syarat berikutnya | Memakai `fv1`; menyatakan rentang, bukan tanggal |
| `monthly_cashflow(p_month)` | **Ada** [Kode] | Ringkasan bulan | Dipakai ulang oleh `financial_stage()` |

Dampak ke desain lama: misi dan XP di sisi klien harus dipindah ke kejadian `closed_day`; rank lama yang bernama "Investor" dan "Pembangun Aset" diganti nama (K-10).
Tidak ada migrasi yang saya jalankan; ini daftar kerja, bukan klaim implementasi.

## 5. DFD v3

Notasi sama dengan dokumen 07 (Yourdon–DeMarco). Level 0 (konteks) tidak berubah bentuk dari 07; yang berubah adalah isi Level 1 dan dua dekomposisi.

### 5.1 Level 1 (v3): delapan proses, enam penyimpanan
| Proses | Peran |
|---|---|
| 1.0 Onboarding dan jalur hambatan | 5 soal, menentukan jalur masuk dan persona |
| 2.0 Pemicu dan pengingat | Menyusun pengingat Tutup Hari, gajian, tagihan; menerima jadwal dari sistem |
| 3.0 Penangkapan | Notifikasi, menu Bagikan, impor, catat manual; hanya menyiapkan item |
| 4.0 Tutup Hari dan Cek saldo | Menutup hari; satu-satunya yang membuat Hari Tertutup |
| 5.0 Buku besar | Satu jalur tulis idempoten, audit |
| 6.0 Perhitungan dan fakta | Ringkasan, kekayaan bersih, fakta untuk tahap |
| 7.0 Konsistensi dan rank kebiasaan | Streak, pemulihan, XP, liga |
| 8.0 Tahap Kebebasan Finansial | Tahap 1–6 dari fakta |

Penyimpanan: D1 Profil, persona, hambatan, jam · D3 Transaksi dan rekening · D4 Antrean dan batch impor · D5 Hari tertutup, streak, XP, rank · D7 Audit dan kunci idempoten · D10 Tahap dan tujuan.
Entitas luar: Pengguna, Sistem notifikasi dan widget, Bank dan e-wallet (termasuk menu Bagikan OS).
Penyedia identitas, blockchain, AI, dan toko aplikasi (di Level 1 v2) tidak digambar karena modulnya ditunda; sumbernya tetap di dokumen 07.

### 5.2 Level 2 · 4.0 Tutup Hari dan Cek saldo
4.1 Kumpulkan item hari ini · 4.2 Konfirmasi atau ubah item · 4.3 Tandai "tidak ada transaksi" · 4.4 Cek saldo dan hitung selisih · 4.5 Tentukan Hari Tertutup · 4.6 Insight kecil.
Intinya: **4.5 adalah satu-satunya tempat hari ditutup**, dan hanya menerima salah satu dari tiga jenis bukti interaksi. Item yang dikonfirmasi mengalir ke 5.0 lewat jalur tulis yang sama dengan pencatatan lain.

### 5.3 Level 2 · 7.0 Konsistensi dan rank kebiasaan
7.1 Catat hari tertutup (unik per tanggal) · 7.2 Hitung streak mingguan dan pembeku · 7.3 Pemulihan setelah hilang · 7.4 Beri XP dan rank kebiasaan · 7.5 Liga kecil (opt-in).
Intinya: tidak ada aliran yang **mengurangi** hari tertutup; liga dan mode tenang hanya aktif sesuai pilihan pengguna.

### 5.4 Yang belum digambar
Level 2 untuk 6.0 dan 8.0 (perhitungan tahap), 2.0 (pengingat), dan 1.0 (onboarding). Activity diagram v3 untuk Tutup Hari, Pemulihan streak, dan Cek saldo juga belum dibuat.
Beri tahu bila ingin diteruskan.

## 6. Metrik dan pagar pengaman
North Star: **Hari Tertutup per minggu per pengguna aktif** (target di-baseline dulu). Pendamping: persen item tertangkap yang dikonfirmasi ≤ 24 jam, waktu median Tutup Hari
(hipotesis < 15 detik), tingkat kembali 7 hari setelah putus, D7/D30/D90. Pagar: lonjakan hari tertutup tanpa interaksi bermakna, keluhan "tertekan".
Rincian hipotesis H-A sampai H-G: dokumen 08 §6.

## 7. Urutan kerja dan gerbang
| Tahap | Isi | Gerbang |
|---|---|---|
| M0 | Keputusan K-7 sampai K-14 | Persetujuan pemilik |
| M1 | Bukti kelayakan tangkap otomatis + jalur Bagikan | ≥ 80% transaksi uji tertangkap benar di perangkat uji (**[Asumsi]**), tanpa teks mentah tersimpan |
| M2 | `closed_days`, `close_day`, `streak_status`, layar Tutup Hari + Cek saldo | Tes SQL (RLS, idempoten, unik per tanggal) dan tes widget lulus |
| M3 | Onboarding 5 soal, pemulihan, mode tenang | Tes alur; uji keterbacaan nada |
| M4 | `financial_stage()`, Tahap 1–6, ganti nama rank | Tinjauan hukum atas nama dan klaim (POJK 6/2026) |
| M5 | Pemicu kontekstual, anggaran otomatis, insight hari ke-3 | Uji A/B H-A dan H-B |
| M6 | Liga kecil, Teman Streak | Hanya bila retensi M2–M5 terbukti |

## 8. Risiko utama
Keandalan tangkap notifikasi di perangkat OEM; hari tertutup palsu; stres karena gamifikasi pada pengguna berutang; klaim "financial freedom" berlebihan; nama tahap menyerupai produk keuangan.
Mitigasi lengkap: dokumen 08 §7.

## 9. Yang tidak saya ketahui
- Apakah pemilik menyetujui "Tutup Hari" dan pemisahan dua jalur rank (K-7, K-8).
- Keandalan tangkap notifikasi di perangkat nyata (belum ada pengujian).
- Seluruh ambang angka (streak 5/7, pembeku 2, tahap 1–6, 80% tangkap, 15 detik) adalah asumsi, bukan hasil pengukuran.
- Skema SQL di §4 belum ditulis atau diuji.
