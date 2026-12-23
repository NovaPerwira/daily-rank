# 08 · Kritik dan rekomendasi fitur — Daily Rank

Status: **DRAFT v0.1 (2026-11-01)**. Ini penilaian kritis, bukan dokumen persetujuan. Sebagian temuan tidak enak dibaca; itu disengaja.

Tujuan yang Anda tetapkan:
1. **Masalah utama:** orang yang **lupa** dan **malas** mencatat keuangan. Alat: **gamifikasi**.
2. **Tujuan akhir pengguna:** **financial freedom**.
3. **Peringkat (rank)** ditentukan dari **personality**.

Label bukti: **[Kode]** terbaca di repo · **[Sumber]** dari publikasi (lihat akhir) · **[Kerangka]** kerangka umum dari literatur perilaku, sumber
primernya belum saya verifikasi di sini · **[Hipotesis]** usulan yang harus diuji · **[Asumsi]** angka pilihan saya.

---

## 0. Ringkasan: enam temuan terpenting

| # | Temuan | Mengapa penting |
|---|---|---|
| 1 | **Gamifikasi kita menghargai mengetik, padahal masalahnya adalah mengetik.** Misi "Catat 3 transaksi" memberi XP untuk pekerjaan yang justru dihindari orang malas, dan mudah dipalsukan dengan catatan sampah | Hadiah harus jatuh pada **hasil** (data lengkap), bukan **usaha** (jumlah ketukan) |
| 2 | **Solusi terbaik untuk orang malas adalah tidak perlu mencatat**, dan fitur itu (tangkap notifikasi) **belum siap produksi**: registry sumber terverifikasi masih kosong [Kode], hanya Android (±79–85% pasar, iOS ±15–21% [Sumber]), dan rentan dimatikan penghemat baterai OEM [Hipotesis] | Seluruh janji produk bertumpu pada pekerjaan yang belum dimulai. Risiko nomor satu |
| 3 | **"Peringkat ditentukan personality" sebaiknya diubah.** Personality yang menentukan *posisi* itu tidak adil dan statis. Personality seharusnya menentukan **jalur, nada, dan target**; *posisi* ditentukan perilaku dan fakta | Peringkat dari sifat bawaan tidak memotivasi dan terasa menghakimi |
| 4 | **Assessment mengukur hal yang salah.** 11 soal berorientasi toleransi risiko investasi, padahal hambatan nyata pengguna adalah *lupa, malas, takut melihat angka, kewalahan* [Kode] | Ia juga menambah paparan regulasi (profil risiko mirip profil investor) tanpa membantu tujuan utama |
| 5 | **Nama rank menjanjikan hal yang tidak diukur.** Rank "Investor" dan "Pembangun Aset" diberikan dari XP kebiasaan, bukan kondisi keuangan [Kode] | Pengguna bisa jadi "Investor" tanpa pernah berinvestasi. Menyesatkan, dan sensitif di bawah POJK 6/2026 |
| 6 | **Cakupan terlalu lebar untuk satu masalah.** 54 layar, modul Bisnis, Trading, Web3, Life RPG, boss, kosmetik. Hampir semuanya tidak menjawab "kenapa orang berhenti mencatat" | Fokus hilang = retensi tidak membaik. Potong dulu, perluas belakangan |

Rekomendasi inti: **ubah unit kebiasaan dari "mencatat" menjadi "menutup hari" (konfirmasi ±10 detik atas data yang sudah tertangkap
otomatis), hadiahi hasil dan konsistensi yang pemaaf, dan jadikan personality pengarah jalur, bukan penentu peringkat.**

---

## 1. Mengapa orang berhenti mencatat

Kerangka umum **[Kerangka]**: perilaku terjadi bila **motivasi, kemampuan (kemudahan), dan pemicu** bertemu (model Fogg). Kebiasaan terbentuk dari
**pemicu → rutinitas → imbalan** yang berulang. Pencatatan gagal biasanya di salah satu titik ini:

| Hambatan | Gejala | Yang seharusnya menjawab | Status di rancangan |
|---|---|---|---|
| **Lupa** (tak ada pemicu) | Mencatat seminggu lalu lenyap | Pemicu yang menempel pada momen nyata: notifikasi pembayaran, jam tutup hari, tanggal gajian, widget | Pengingat jam tetap ada; pemicu kontekstual belum |
| **Malas** (usaha terlalu besar) | "Nanti saja" | Usaha mendekati nol: tangkap otomatis, konfirmasi satu ketuk, default pintar | Ada di desain, **belum jalan** (T2) |
| **Tak lihat manfaat** (imbalan tertunda) | "Buat apa?" | Imbalan cepat dan berarti: insight di hari ke-3, bukan hanya XP | XP ada; insight dini belum |
| **Takut melihat angka** | Berhenti setelah satu bulan boros | Pengalaman tanpa rasa malu, bahasa netral, mode tenang | Belum ada |
| **Kewalahan** (setup berat) | Berhenti di hari pertama | Nilai dalam 60 detik; setup bertahap | Setup 4 langkah yang bisa dilewati sudah baik |
| **Gagal sekali lalu menyerah** ("what-the-hell effect") | Streak putus lalu hilang | Konsistensi yang pemaaf, jalan kembali ramah | **Belum ada** (T3) |

## 2. Penilaian kritis atas rancangan saat ini

### 2.1 Yang sudah benar (pertahankan)
- **Angka jujur dan berlabel** (Tercatat, Perkiraan). Ini kepercayaan, syarat orang mau menyerahkan data hariannya.
- **XP tidak untuk besar uang atau risiko**; peringkat opt-in dan anonim; tanpa hadiah acak di jalur inti [Kode].
- **Semua sumber otomatis punya saklar**, dan mematikan tidak menghapus data.
- **Antrean tinjauan**: tidak ada yang dicatat diam-diam. Benar secara data, dan ia bahan baku "Tutup Hari".

### 2.2 Temuan dan perbaikan

**T1. Hadiah jatuh pada usaha, bukan hasil.** Misi "Catat 3 transaksi" mendorong kuantitas. Pengguna disiplin yang mencatat 1 transaksi lengkap "gagal"; yang
mengetik 3 catatan asal "berhasil". Imbalan eksternal atas aktivitas yang ingin dibentuk jadi kebiasaan dapat menggerus motivasi internal ketika imbalan
berhenti (efek *overjustification*) **[Kerangka]**.
→ Imbalan atas *keadaan data* (hari tertutup, saldo cocok, antrean kosong), bukan jumlah ketukan. Lihat §3.

**T2. Pilar utama (otomatisasi) belum nyata.** Registry notifikasi produksi kosong, belum diuji di perangkat, hanya Android [Kode]. Android ±79–85% di Indonesia dan
iOS ±15–21% [Sumber], sehingga **kira-kira 1 dari 5 pengguna tidak mendapat solusi utama sama sekali**. Pabrikan tertentu mematikan layanan latar secara agresif;
keandalan tangkap notifikasi belum teruji [Hipotesis].
→ (a) Jadikan pengumpulan sampel notifikasi nyata (BCA, GoPay, OVO, Dana, ShopeePay, Jago, dst., dengan izin dan disamarkan) pekerjaan nomor satu; (b) bangun **jalur iOS
yang setara** (bagikan struk atau screenshot ke app, impor mutasi, cek saldo); (c) uji keandalan di Xiaomi, Oppo, Vivo, Samsung sebelum beta.

**T3. Streak tanpa jalan kembali.** Streak putus yang mengubah rasa bersalah menjadi alasan berhenti adalah pola umum di aplikasi kebiasaan **[Kerangka]**. Desain v2
punya "pembeku streak" tetapi belum ada skenario "kamu hilang 9 hari".
→ Streak mingguan ("5 dari 7 hari"), pembeku otomatis, **Pemulihan** ("Selamat datang kembali: tutup 1 hari untuk memulihkan"), dan hitungan "total hari tertutup"
yang tidak pernah turun. Kalimat kembali harus hangat, bukan merah.

**T4. Peringkat dari personality: konsepnya perlu dikoreksi.** Lihat §4.

**T5. Assessment mengukur risiko investasi, bukan hambatan mencatat.** Soal horizon, penurunan 20%, kuis imbal hasil dan diversifikasi [Kode] berguna untuk profil
investor, bukan untuk "kenapa kamu berhenti mencatat". Ia memperpanjang pintu masuk dan menambah paparan regulasi.
→ Ganti dengan 5 soal berbasis hambatan (§4.4). Profil risiko investasi pindah ke modul Investasi yang opsional.

**T6. Nama rank vs isinya.** Lihat §4.2.

**T7. Leaderboard bisa mematahkan yang sedang berjuang.** Peringkat global membandingkan orang yang sangat berbeda. Yang di bawah merasa kalah, yang di atas kehabisan
target. Anonimisasi melindungi privasi, bukan perasaan **[Kerangka]**.
→ **Liga kecil** (±30 orang dengan tahap dan persona mirip), mingguan, naik-turun satu divisi, **mati bawaan** untuk persona yang tidak suka kompetisi.

**T8. Boss tagihan: niat baik, risiko stres.** Mengubah tagihan nyata menjadi "monster dengan HP" menyenangkan bagi sebagian orang dan menyakitkan bagi yang menunggak [Hipotesis].
→ Bingkai positif ("Tagihan Terkendali"), tanpa kata "boss" untuk persona Guardian, dan mati otomatis bila ada tunggakan.

**T9. Multi-pengguna dikecualikan.** PRD §6 mengeluarkan "multi-user/household sharing" [Kode]. Padahal akuntabilitas sosial adalah pemicu kebiasaan yang kuat dan banyak
keuangan dikelola berpasangan atau keluarga [Hipotesis].
→ **Teman Streak** ringan: dua orang saling melihat *status hari tertutup* saja (tanpa nominal), opt-in. Berbagi anggaran rumah tangga tetap ditunda.

**T10. Sinkron cloud mati bawaan.** Alasannya benar (privasi), tetapi pengguna yang kehilangan ponsel kehilangan seluruh kebiasaan dan riwayat, dan itu pemicu berhenti permanen.
→ Tawarkan **cadangan terenkripsi** pada momen bernilai (setelah 7 hari tertutup), dengan penjelasan jujur, tetap opt-in.

**T11. Aha moment terlalu lambat.** Insight berguna ("makanan 38% pengeluaranmu") baru muncul setelah data menumpuk; pengguna malas berhenti sebelum itu.
→ **Insight Hari ke-3** dari 3 hari data, atau dari impor mutasi 1 bulan di hari pertama yang langsung memberi riwayat.

**T12. Cakupan.** Modul Bisnis, Trading, Investasi, Web3, Life RPG, kosmetik avatar tidak menjawab satu pun hambatan di §1. Lihat triase di §5.

## 3. Rekomendasi inti: satu lingkaran, bukan banyak fitur

```
 PEMICU -> TANGKAP (otomatis / satu ketuk) -> TUTUP HARI (±10 detik) -> DAMPAK (insight kecil) -> IMBALAN (konsistensi) -> LANGKAH BERIKUT -> (kembali ke PEMICU)
```

### 3.1 "Tutup Hari" menggantikan "Catat"
**Definisi usulan [Hipotesis]:** sebuah hari **tertutup** bila pengguna melakukan salah satu:
1. mengonfirmasi semua item antrean hari itu (≥ 1 item), atau
2. menandai **"Tidak ada transaksi hari ini"** secara eksplisit (agar hari kosong tidak terhitung diam-diam), atau
3. mengisi **Cek saldo** (§3.3) dan selisihnya dapat dijelaskan.

Ini menjawab malas (usaha ±10 detik), lupa (satu pemicu: "Tutup hari?"), dan T1. Streak, misi, dan ritual mingguan semuanya berdasar pada **Hari Tertutup**.

### 3.2 Streak yang pemaaf (T3)
- Tujuan mingguan "5 dari 7 hari tertutup", bukan 7 dari 7.
- Pembeku streak otomatis (2 per bulan), terpisah dari XP, tidak bisa dibeli.
- Alur **Selamat datang kembali** setelah ≥ 3 hari hilang: tampilkan "kamu pernah menutup N hari" (kemajuan permanen), tawarkan tutup 1 hari untuk memulihkan.
- **Mode tenang**: menyembunyikan streak, peringkat, dan XP; hanya "Tutup hari" dan insight. (Baru, belum ada di spesifikasi.)

### 3.3 Mode tanpa-input dan "Cek saldo 10 detik"
Untuk yang paling malas: pengguna hanya mengonfirmasi yang tertangkap, ditambah **sekali sehari atau seminggu** mengetik satu angka: saldo tunai atau e-wallet sekarang.
Aplikasi menghitung **uang yang tak tercatat** = perubahan saldo − transaksi tercatat, dan menampilkannya tanpa menghakimi ("±Rp 85.000 belum terjelaskan, tandai Tunai?").
Ini mengubah rekonsiliasi (S-17, sudah ada) dari fitur "akuntan" menjadi **jalan pintas pelacakan** yang menjaga kekayaan bersih tetap benar tanpa catatan rinci.
Konsekuensi jujur: pengeluaran tak terperinci menjadi satu baris "Tidak terperinci", jadi insight kategori kurang tajam. Itu pertukaran yang disengaja demi kelengkapan.

### 3.4 Pemicu yang menempel pada momen nyata (lupa)
Urut dari yang paling menjanjikan **[Hipotesis]**:
1. **Notifikasi pembayaran tertangkap** → satu ketuk "Betul / Ubah" (momen paling segar).
2. **Tutup hari** pada jam pilihan pengguna, nada sesuai persona.
3. **Tanggal gajian**: saat penghasilan masuk, tawarkan "sisihkan dulu" (alokasi tujuan) sebelum belanja. Momen berdaya ungkit tertinggi untuk financial freedom.
4. **Jatuh tempo tagihan** dari catatan berulang.
5. **Widget layar utama, Quick Settings tile, dan menu Bagikan** (bagikan screenshot struk atau bukti transfer ke Daily Rank). Menu Bagikan juga solusi iOS.
6. Eksperimen terpisah: **catat lewat chat** (WhatsApp atau Telegram). Biaya integrasi dan aspek hukum belum dikaji.

### 3.5 Insight dini (T11)
Dalam 3 hari data atau impor 1 bulan: satu kartu "ke mana uangku pergi" berlabel Tercatat. Ini imbalan intrinsik yang sesungguhnya; XP hanya penghantarnya.

## 4. Peringkat dan personality: model yang disarankan

### 4.1 Masalah dengan "peringkat ditentukan personality"
- Personality relatif stabil, jadi peringkat dari sifat tidak bisa "dinaikkan", padahal peringkat seharusnya memberi rasa maju.
- Tipologi kita (Guardian, Strategist, Explorer, Challenger) adalah **tipologi buatan sendiri, belum divalidasi** **[Hipotesis]**. Menjadikannya penentu peringkat memberi bobot pada
  sesuatu yang belum terbukti.
- Peringkat berbeda untuk sifat berbeda memunculkan pertanyaan keadilan.

### 4.2 Dua jalur, personality sebagai pengarah

| Jalur | Mengukur | Dihitung dari | Bergerak | Nama (usulan) |
|---|---|---|---|---|
| **Rank Kebiasaan** | Konsistensi | Hari Tertutup, tinjauan mingguan, kontribusi tujuan, belajar | Harian | **Mulai, Rutin, Terjaga, Konsisten, Mahir, Panutan** (mengganti "Investor", "Pembangun Aset" yang menyesatkan) |
| **Tahap Kebebasan Finansial** | Kondisi keuangan nyata | **Fakta dari server**, bukan XP | Bulanan | **1 Tahu, 2 Stabil, 3 Aman, 4 Bertumbuh, 5 Mandiri, 6 Bebas** |

Tahap Kebebasan memakai angka yang sudah ada di model data (`financial-data-model.md` §12, formula `fv1`) **[Kode]**. Ambang di bawah adalah **[Asumsi]** untuk diuji:

| Tahap | Syarat (semua dari fakta Tercatat) | Quest utama |
|---|---|---|
| 1 Tahu | ≥ 3 minggu data hampir lengkap (hari tertutup ≥ 60%) | Lengkapi gambaran uangmu |
| 2 Stabil | Tidak minus 2 bulan; dana darurat ≥ 1 bulan pengeluaran esensial | Dana darurat 1 bulan |
| 3 Aman | Dana darurat ≥ 3 bulan; utang konsumtif tidak bertambah | Dana darurat 3 bulan, kurangi utang |
| 4 Bertumbuh | Tingkat menabung ≥ 20% selama 3 bulan | Sisihkan rutin saat gajian |
| 5 Mandiri | Penghasilan pasif menutup ≥ 25% pengeluaran esensial (rentang skenario, berlabel Perkiraan) | Tambah sumber penghasilan |
| 6 Bebas | Rasio FI ≥ 100% (rentang skenario, bukan tanggal) | Pertahankan dan nikmati |

Dua keuntungan: pengguna berpenghasilan kecil tetap **melihat kemajuan** (tahap 1–3 realistis dalam hitungan bulan, sedangkan "bebas finansial" bisa bertahun-tahun, sehingga
satu tujuan akhir akan terasa jauh), dan **nama tahap tidak berbohong** karena didasarkan fakta.

### 4.3 Peran personality (yang sebenarnya)
Personality **mengatur pengalaman**, tidak menentukan posisi:

| Persona | Yang memotivasi | Nada pengingat | Quest yang ditonjolkan | Kompetisi |
|---|---|---|---|---|
| Guardian | Rasa aman | Lembut, tenang | Dana darurat, Tutup hari | Mati bawaan, mode tenang ditawarkan |
| Strategist | Kendali | Ringkas, berdata | Anggaran, tinjauan mingguan | Opsional |
| Explorer | Rasa ingin tahu | Pertanyaan, fakta menarik | Insight, materi belajar | Opsional |
| Challenger | Pembuktian | Kompetitif | Liga mingguan, tantangan | Menyala bawaan (liga kecil) |

Persona juga menentukan **kalibrasi target** (misalnya tingkat menabung yang ditawarkan) dan **liga** (cohort mirip), bukan skor. Pengguna **boleh mengganti persona kapan saja**,
dan tidak ada fitur yang dikunci oleh persona.

### 4.4 Assessment 5 soal berbasis hambatan (usulan)
1. Apa yang paling ingin kamu capai? (aman, bebas utang, menabung, bebas finansial)
2. **Kenapa selama ini susah mencatat?** (lupa, malas, tak tahu manfaat, takut lihat angka, terlalu ribet): **soal terpenting**
3. Berapa detik per hari yang realistis? (10, 30, 2 menit)
4. Penghasilanmu: tetap, tidak tetap, campuran?
5. Gaya yang cocok? (tenang, rencana, belajar, tantangan)

Jawaban 2 dan 3 menentukan **jalur masuk**: *lupa* → pemicu dan widget; *malas* → mode tanpa-input dan impor di hari pertama; *takut lihat angka* → mode tenang dan awal positif;
*kewalahan* → setup minimal. Profil risiko investasi (11 soal lama) pindah ke modul Investasi opsional.

## 5. Triase fitur

Verdict: **Inti** (selesaikan dulu) · **Ubah** (ada, desain ulang) · **Tambah** (belum ada) · **Tunda** · **Hapus** (keluar lingkup).

| Fitur | Verdict | Alasan | Tindakan |
|---|---|---|---|
| Tangkap notifikasi | **Inti** | Jawaban langsung untuk malas dan lupa | Sampel nyata, uji perangkat OEM (T2) |
| Tutup Hari (konfirmasi antrean) | **Tambah, Inti** | Unit kebiasaan baru (§3.1) | Desain ulang Beranda di sekitarnya |
| Cek saldo 10 detik | **Ubah, Inti** | Pelacakan tanpa-input (§3.3) | Tampil di Beranda, bukan di Rekening |
| Catat cepat, teks, scan struk | Pertahankan | Jalur cadangan; teks tercepat | Tambah suara dan menu Bagikan |
| Widget, Quick tile, menu Bagikan | **Tambah** | Pemicu dan jalur iOS | Prioritas tinggi |
| Impor file | Pertahankan | Aha moment hari pertama (T11) | Pindah ke onboarding: "isi riwayat 1 bulan" |
| Antrean tinjauan | **Inti** | Bahan baku Tutup Hari | Tambah aksi massal "Betul semua" |
| Misi harian | **Ubah** | Beri imbalan hasil, bukan ketukan (T1) | Misi: tutup hari, cek saldo, tinjau antrean |
| Streak | **Ubah** | Pemaaf, mingguan, ada pemulihan (T3) | §3.2 |
| XP dan rank | **Ubah** | Dua jalur; ganti nama (§4.2) | Pisahkan Rank Kebiasaan dan Tahap Kebebasan |
| Papan peringkat | **Ubah** | Liga kecil, opt-in (T7) | Mati bawaan untuk Guardian |
| Boss tagihan | **Ubah** atau Tunda | Risiko stres (T8) | Bingkai "Tagihan Terkendali" |
| Pencapaian | Pertahankan (kecil) | Merayakan milestone nyata | Kaitkan dengan Tahap Kebebasan |
| Karakter dan kosmetik | **Tunda** | Tidak menjawab hambatan apa pun | Setelah retensi terbukti |
| Asisten AI (chat) | **Ubah** | Biaya tinggi, nilai tidak pasti; nilai terbesar adalah **insight proaktif** | Mulai dari kartu insight mingguan; chat menyusul |
| Anggaran | **Ubah** | Anggaran manual itu usaha besar | **Anggaran otomatis** dari 3 bulan riwayat, satu ketuk setuju |
| Tujuan dan alokasi | **Inti** | Jembatan ke financial freedom | Kaitkan ke tanggal gajian |
| Kebebasan finansial (fv1) | **Ubah** | Terlalu jauh untuk motivasi harian | Tahap 1–6 (§4.2), bukan satu angka jauh |
| Kekayaan bersih | **Inti** | Ukuran kemajuan paling jujur | Satu definisi (C-03) |
| Sinkron cloud | Pertahankan | Cadangan melindungi kebiasaan (T10) | Tawarkan pada momen bernilai |
| Wallet Web3 | **Tunda** (modul opsional) | Segmen sempit, hanya akun wallet, menambah permukaan hukum dan serangan | Sembunyikan di Fitur lanjutan |
| Sumber penghasilan majemuk | Tunda | Berguna untuk freelancer, bukan masalah inti | Setelah M6 |
| Bisnis, Trading, Investasi | **Tunda** | Di luar tujuan | Modul opsional, mati bawaan |
| Life RPG Pack | **Hapus dari lingkup** | Melenceng dari fokus keuangan | Sesuai `docs/app-flow-v2.md` §10 |
| Mode tenang | **Tambah** | Mencegah gamifikasi jadi beban | Baru |
| Teman Streak | **Tambah** (kecil) | Akuntabilitas tanpa membuka angka (T9) | Eksperimen |

Bila triase diterima, layar yang **wajib** untuk beta turun dari 54 menjadi sekitar 20 (Beranda dan Tutup Hari, Transaksi, Antrean, Catat, Cek saldo, Rekening, Tujuan,
Tahap Kebebasan, Progres/Rank, Sumber otomatis, Notifikasi on/off, Impor, Misi, Profil, onboarding, setup). Angka ini estimasi saya.

## 6. Eksperimen dan metrik

North Star tetap **Weekly Active Recorders**, diperluas untuk tujuan ini dengan **Hari Tertutup per minggu per pengguna aktif**. Target harus **di-baseline**, bukan dijanjikan.

| Hipotesis | Uji | Terbukti jika | Jika gagal |
|---|---|---|---|
| H-A: Mode konfirmasi-saja menghasilkan lebih banyak hari tertutup daripada pencatatan manual | A/B di beta Android | Hari Tertutup per minggu lebih tinggi, koreksi tidak naik | Perbaiki akurasi tangkap dulu |
| H-B: Tutup Hari selesai < 15 detik (**[Asumsi]**) | Ukur waktu buka sampai tutup | Median di bawah ambang | Sederhanakan antrean, tambah "Betul semua" |
| H-C: Streak pemaaf memulihkan pengguna yang putus | Bandingkan kembalinya 7 hari setelah putus antar varian | Tingkat kembali lebih tinggi | Ubah nada atau jalan lain |
| H-D: Cek saldo menjaga kekayaan bersih akurat tanpa catatan rinci | Bandingkan dengan pencatat rinci | Selisih kecil, retensi lebih baik | Pelengkap, bukan pengganti |
| H-E: Assessment berbasis hambatan mengarahkan jalur lebih baik | A/B onboarding | Aktivasi dan D7 lebih baik | Jangan campur kerangka |
| H-F: Liga kecil lebih memotivasi daripada papan global | A/B pada persona kompetitif | Keterlibatan naik, tak ada lonjakan berhenti di peringkat bawah | Matikan kompetisi bawaan |
| H-G: Tahap 1–6 memberi rasa maju lebih baik daripada satu tujuan FI | Survei kemajuan, retensi D30 | Persepsi dan D30 lebih tinggi | Pertahankan tujuan FI saja |

Metrik pendamping: persentase item tertangkap yang dikonfirmasi dalam 24 jam; porsi transaksi otomatis vs manual; tingkat pemulihan pasca-putus; D7, D30, D90.
Pagar pengaman: tidak ada kenaikan keluhan "merasa tertekan", tidak ada lonjakan hari tertutup palsu (hari ditutup tanpa interaksi bermakna).

## 7. Risiko dan etika dari rekomendasi ini

| Risiko | Mitigasi |
|---|---|
| Tangkap notifikasi tidak andal di banyak perangkat | Uji OEM sebelum beta; jalur cadangan (Bagikan, impor, cek saldo) |
| "Tutup Hari" bisa dipalsukan | Hari tertutup hanya bila ada interaksi bermakna; deteksi pola; XP kecil untuk satu ketukan |
| Gamifikasi manipulatif (takut kehilangan streak) | Streak pemaaf, mode tenang, tanpa notifikasi rasa bersalah, tanpa hadiah acak |
| Pengguna berutang tertekan oleh boss atau peringkat | Mati otomatis bila ada tunggakan; nada netral |
| "Financial freedom" dijanjikan berlebihan | Selalu rentang dan label Perkiraan; tanpa tanggal pasti; disclaimer edukatif (POJK 6/2026) |
| Nama tahap atau rank menyerupai produk keuangan | Nama netral (§4.2); tinjauan hukum (K-4) |
| Personalisasi bias atau melabeli | Persona bisa diganti, tidak mengunci fitur, tidak menentukan posisi |

## 8. Urutan kerja yang disarankan (tanpa tanggal)

1. **Bukti kelayakan tangkap otomatis** (T2): sampel notifikasi nyata, adaptor tervalidasi, uji OEM, jalur Bagikan untuk iOS. *Gerbang:* ≥ 80% transaksi uji tertangkap benar di perangkat uji (**[Asumsi]**), tanpa teks mentah tersimpan.
2. **Tutup Hari + Cek saldo + streak pemaaf** (§3): satu layar Beranda baru. Perubahan paling berdaya ungkit.
3. **Assessment 5 soal berbasis hambatan** dan jalur masuk per hambatan (§4.4).
4. **Pisahkan Rank Kebiasaan dan Tahap Kebebasan**, ganti nama rank (§4.2). Perlu fungsi server untuk fakta tahap (perpanjang `monthly_cashflow`, tambah cakupan dana darurat).
5. **Pemicu kontekstual**: gajian, tagihan, widget, Bagikan.
6. **Anggaran otomatis** dan insight hari ke-3.
7. Baru kemudian: liga kecil, Teman Streak, Asisten proaktif.
8. Tunda: Web3, Bisnis, Trading, Life RPG, kosmetik.

## 9. Keputusan untuk pemilik

| # | Keputusan | Rekomendasi |
|---|---|---|
| K-7 | Unit kebiasaan: "Catat" atau "Tutup Hari" | **Tutup Hari** |
| K-8 | Peringkat: ditentukan personality atau perilaku dan fakta | **Perilaku dan fakta**; personality sebagai pengarah |
| K-9 | Assessment: risiko investasi atau hambatan mencatat | **Hambatan mencatat** (5 soal) |
| K-10 | Nama rank "Investor", "Pembangun Aset": pertahankan atau ganti | **Ganti** dengan nama netral |
| K-11 | Streak: ketat atau pemaaf | **Pemaaf** |
| K-12 | Papan peringkat global atau liga kecil | **Liga kecil**, opt-in |
| K-13 | Web3, Bisnis, Trading, Life RPG, kosmetik | **Tunda atau hapus** dari beta |
| K-14 | Mode tenang | **Tambah** |

## Sumber

- [StatCounter: pangsa OS mobile Indonesia](https://gs.statcounter.com/os-market-share/mobile/indonesia) dan [versi mobile + tablet](https://gs.statcounter.com/os-market-share/mobile-tablet/indonesia): Android 79,16% / iOS 20,79% (mobile, Sep 2026); Android 85,13% / iOS 14,72% (mobile + tablet, Nov 2025).
- [MobiLoud: pangsa Android vs iOS 2026](https://www.mobiloud.com/blog/android-vs-ios-market-share/) (rata-rata Jan–Sep 2026: iOS 17,7%, Android 82,3%, mengutip StatCounter).
- [Bloomberg Technoz: Android kuasai 90% pasar](https://www.bloombergtechnoz.com/detail-news/62756/android-kuasai-90-pasar-iphone-masih-bisa-bertahan) (perkiraan Feb 2025: ±85–90%).
- Kerangka perilaku (model Fogg, siklus kebiasaan, overjustification, "what-the-hell effect"): pengetahuan umum dari literatur psikologi perilaku; **sumber primernya belum saya verifikasi di sini**, jadi dipakai sebagai kerangka berpikir, bukan bukti kuantitatif.
