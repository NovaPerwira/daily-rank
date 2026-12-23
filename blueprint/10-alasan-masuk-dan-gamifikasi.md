# 10 · Alasan masuk dan sistem gamifikasi — Daily Rank

Status: **DRAFT v0.1 (2026-11-01)**. Melengkapi `08-kritik-dan-rekomendasi-fitur.md` dan `09-blueprint-v3-tutup-hari-dan-dfd.md`; tidak menggantikannya.
Pemicunya adalah masukan pemilik: *"kurang kerasa sistem gamifikasinya dan alasan orang masuk juga kurang ada."* Masukan itu benar, dan sebagian penyebabnya
ada di dokumen 08 dan 09 yang saya tulis.

Label: **[Kode]** terbaca di repo · **[Kerangka]** kerangka umum dari literatur perilaku (sumber primer belum saya verifikasi) · **[Hipotesis]** harus diuji ·
**[Asumsi]** angka pilihan saya. **Tidak ada angka pengguna, hasil riset, atau testimoni yang diklaim di sini**; semua angka di layar adalah contoh.

---

## 1. Diagnosis: kenapa belum terasa

| Masalah | Penyebab (di rancangan saya) | Perbaikan |
|---|---|---|
| Gamifikasi tidak terasa | Setelah kritik "hadiah untuk usaha" (08 T1), saya meredam gamifikasi: XP hanya chip kecil, tidak ada momen perayaan, tidak ada kemajuan yang terlihat | Tetap hadiahi **hasil**, tapi buat terasa: level dengan cincin XP, api streak besar, misi harian, peti, jalur, liga |
| Tidak ada alasan masuk | Onboarding dimulai dari form dan assessment, bukan dari nilai. Tidak ada jawaban atas "kenapa saya harus pakai ini, sekarang?" | Alur 6 langkah yang mulai dari masalah pengguna, tujuan, rencana 90 hari, pratinjau insight, dan komitmen |
| Tidak ada tarikan setelah hari pertama | Hanya Tutup Hari dan Tahap; tidak ada hal yang ditunggu | Peti harian dan mingguan (isi terlihat), liga mingguan, teman streak, quest di Jalur Kebebasan |

Prinsip yang tetap (dari 08): **hadiah untuk hasil, streak pemaaf, XP bukan dari besar uang, mode tenang tersedia, tanpa hadiah acak.**
Yang berubah: **perayaan, kemajuan yang terlihat, dan tujuan yang ditunggu** sekarang dirancang sengaja.

## 2. Alasan orang masuk

### 2.1 Tangga nilai [Hipotesis]
| Tingkat | Janji | Bukti di produk |
|---|---|---|
| Fungsional | "10 detik sehari, tanpa mengetik tiap pengeluaran" | Tutup Hari, tangkap notifikasi (Android), Bagikan, impor |
| Emosional | "Berhenti merasa bersalah soal uang" | Bahasa netral, streak pemaaf, mode tenang, sambutan kembali |
| Kemajuan | "Aku tahu langkah berikutnya menuju bebas finansial" | Tahap 1–6 dari angka nyata, Jalur Kebebasan, rencana 90 hari |
| Sosial | "Ada yang menjaga aku konsisten" | Teman streak (tanpa nominal), liga opt-in |
| Identitas | "Aku orang yang sudah rutin mengurus uang" | Level, rank kebiasaan, lencana |

Pesan utama (copy) dimulai dari empati: **"Berhenti mencatat? Kamu tidak sendirian."** Klaim yang tidak boleh dipakai: jumlah pengguna, persentase keberhasilan,
"pasti bebas finansial", testimoni yang tidak nyata.

### 2.2 Momen pemicu orang mencoba [Hipotesis]
Gajian dan awal bulan · habis menyadari saldo tipis · baru punya utang atau cicilan · awal tahun atau momen perubahan hidup · diajak teman. Kanal dan pesan
untuk tiap momen belum diuji; ini daftar untuk eksperimen akuisisi, bukan temuan.

### 2.3 Alur onboarding 6 langkah
| # | Layar | Tujuan |
|---|---|---|
| 0 | **R-01** Kenapa Daily Rank | Empati dan 4 alasan, dalam satu layar |
| 1 | **R-02** Tujuan | Pilih tujuan (dana darurat, bebas utang, liburan, rumah, bebas finansial); menentukan quest |
| 2 | **V3-01** Hambatan | "Kenapa susah mencatat?" menentukan jalur dan pengingat (lihat 08 §4.4) |
| 3 | **V3-02** Jalur masuk | Ringkasan rencana awal sesuai hambatan |
| 4 | **R-03** Rencana 90 hari | Hari 1, 7, 21, 60, 90 dengan hadiah; berlabel Perkiraan |
| 5 | **R-04** Lihat nilainya dulu | Insight contoh (berlabel Contoh) dan ajakan impor mutasi 1 bulan untuk insight nyata hari ini |
| 6 | **R-05** Komitmen | Jam Tutup Hari, pemicu (notifikasi, gajian), teman streak opsional, Peti Pemula menunggu |
| – | **R-06** Cara kerjanya | Penjelasan lingkaran dan aturan jujur; bisa dibuka kapan saja |

Aktivasi didefinisikan sebagai **Hari Tertutup pertama dalam 24 jam setelah daftar** [Hipotesis]. "Aha" adalah insight pertama dari data nyata (impor atau 3 hari data).

## 3. Sistem gamifikasi

### 3.1 Lingkaran inti
`Tangkap → Tutup Hari → XP dan streak → Peti dan level → Jalur Kebebasan → alasan untuk kembali besok`. Setiap kali pengguna menutup hari, ia **melihat** kemajuan
(layar V3-06) dan punya **hal yang ditunggu** (peti, liga, tahap).

### 3.2 XP: hanya dari kebiasaan [Asumsi untuk semua angka]
| Sumber | XP |
|---|---|
| Tutup Hari | +10 |
| Cek saldo 10 detik | +5 |
| Tinjau antrean sebelum 24 jam | +5 |
| Combo 3 hari berturut-turut | +5 |
| Tinjauan mingguan | +20 |
| Setoran ke tujuan (alokasi) | +15 |
| Quest Jalur (mis. dana darurat 3 bulan) | +200 |

**Tidak pernah** ada XP untuk besar uang, untung trading, atau risiko. Batas harian pada sumber berulang dan deteksi "hari ditutup tanpa interaksi bermakna" (08 §7) mencegah penyalahgunaan.

### 3.3 Level
XP per level = 300 + 25 × (level − 1) **[Asumsi]**. Dengan sekitar 50 XP per hari aktif, level 7 tercapai di kisaran hari ke-42 (contoh di layar). Tiap level membuka sesuatu yang
terlihat: slot pembeku streak, kosmetik, lencana. Level dan **rank kebiasaan** (08 §4.2) sejalan; **Tahap Kebebasan** tetap terpisah dan dihitung dari fakta.

### 3.4 Streak yang pemaaf (dari 08 §3.2)
Tujuan mingguan 5 dari 7 hari; pembeku streak otomatis; sambutan kembali; **total hari tertutup tidak pernah berkurang**. Api streak ditampilkan besar karena itu bagian dari
rasa bangga, tetapi kehilangannya tidak dihukum.

### 3.5 Misi dan peti
- **Misi harian:** 3 misi berbasis hasil (Tutup Hari, Cek saldo, tinjau cepat). Selesai 3 → **Peti Harian**.
- **Peti Mingguan:** tutup 5 dari 7 hari.
- **Isi peti terlihat sebelum dibuka dan pasti** (XP bonus, pembeku streak, kosmetik). Ini sengaja menghindari hadiah acak (loot box), yang tidak sesuai untuk produk keuangan.
- Hadiah kosmetik tidak berpengaruh pada XP.

### 3.6 Jalur Kebebasan
Peta tahap 1–6 dengan simpul quest dan peti di antaranya. Tahap dihitung dari angka Tercatat (09 §3); quest memberi XP. Tahap 5 dan 6 berupa rentang perkiraan, bukan tanggal.

### 3.7 Liga dan teman (sosial, opt-in)
- **Liga mingguan:** ±30 orang dengan tahap mirip, 5 teratas naik dan 2–5 terbawah turun [Asumsi]. Nama disamarkan untuk orang asing. Mati bawaan untuk persona yang tidak suka kompetisi.
- **Teman streak:** dua orang saling melihat status hari tertutup saja; tantangan bersama. Tidak ada peringkat antar teman, tidak ada nominal.

### 3.8 Aturan etika (tidak boleh dilanggar)
1. Tidak ada hadiah acak atau "hampir menang".
2. Tidak ada notifikasi rasa bersalah; pengingat berhenti sendiri setelah 3 kali diabaikan.
3. Peringkat dan liga selalu bisa dimatikan; **mode tenang** menyembunyikan semua elemen game.
4. Tidak ada XP dari besar uang atau risiko; tidak ada dorongan berinvestasi lewat game.
5. Aksi destruktif memakai konfirmasi; aksi yang bisa dibalik memakai Urungkan.
6. Semua angka perkiraan berlabel Perkiraan; tidak ada janji hasil.

## 4. Peta layar

| Layar | Isi |
|---|---|
| V3-03 Beranda | Level ring, streak, Tutup Hari + XP, misi harian, Peti Mingguan, Liga, minggu ini, Jalur |
| V3-06 Hari tertutup | Perayaan: api, +XP dengan rinciannya, level, misi 3/3, Peti terbuka |
| Q-01 Peti harian | Isi terlihat dan pasti |
| Q-02 Jalur Kebebasan | Peta 6 tahap, quest aktif |
| Q-03 Liga mingguan | Papan 30 orang, zona naik dan turun, opt-in |
| Q-04 Naik level | Perayaan dan hal yang dibuka |
| Q-05 Teman streak | Streak bersama dan tantangan bersama |
| R-01 sampai R-06 | Alasan masuk (lihat 2.3) |

## 5. Eksperimen [Hipotesis]
| # | Hipotesis | Ukuran |
|---|---|---|
| H-H | Pratinjau insight sebelum daftar menaikkan aktivasi | Hari Tertutup pertama dalam 24 jam, dengan dan tanpa R-04 |
| H-I | Peti dengan isi terlihat sama efektifnya dengan peti misteri tanpa risiko etika | Hari Tertutup per minggu, keluhan |
| H-J | Perayaan setelah Tutup Hari menaikkan kembali besok (D1) | D1, D7 |
| H-K | Teman streak menaikkan retensi pada yang mengajak | D30 antar pengguna dengan dan tanpa teman |
| H-L | Liga kecil menaikkan keterlibatan tanpa menaikkan berhenti di peringkat bawah | Keterlibatan, berhenti per divisi |
| H-M | Rencana 90 hari memperjelas tujuan dan menaikkan penyelesaian onboarding | Penyelesaian onboarding |

Pagar pengaman: keluhan "tertekan", lonjakan hari tertutup tanpa interaksi bermakna, penggunaan mode tenang yang meningkat tajam (tanda gamifikasi terlalu menekan).

## 6. Risiko
| Risiko | Mitigasi |
|---|---|
| Gamifikasi menggeser fokus dari uang ke permainan | Hadiah hanya dari kebiasaan; Jalur dan Tahap tetap dari fakta; mode tenang |
| Pengguna berutang tertekan oleh liga atau peringkat | Opt-in; otomatis mati bila ada tunggakan; nada netral |
| Rencana 90 hari dibaca sebagai janji | Label Perkiraan, asumsi bisa diubah, tanpa klaim hasil |
| Insight contoh dianggap data nyata | Label Contoh, data fiktif, disclaimer |
| Peti dan XP terasa seperti judi | Isi terlihat dan pasti; tanpa acak |

## 7. Yang belum diketahui
- Apakah level dan peti benar-benar menaikkan retensi pada orang yang sering lupa; ini hipotesis (H-J), belum diuji.
- Angka XP, kurva level, dan ukuran liga adalah asumsi.
- Alasan masuk terkuat untuk segmen sasaran belum diteliti; daftar di 2.2 adalah hipotesis.
- Belum ada implementasi Flutter; semua ini baru desain dan prototipe.

## 8. Arsitektur navigasi (v5)

Masukan lanjutan: "navbar dan halamannya kurang jelas". Diagnosis di desain sebelumnya: (1) label tab 10 px berkontras rendah dan Profil memakai satu slot;
(2) halaman gamifikasi (Liga, Peti, Teman, Streak, Karakter) tidak punya rumah dan hanya bisa dicapai lewat kartu di Beranda; (3) header halaman tidak seragam dan
halaman dalam kehilangan bilah tab; (4) "Tujuan" dan "Progres" bertumpuk makna.

| Tab | Isi | Halaman |
|---|---|---|
| **Hari ini** | Rumah kebiasaan harian | Beranda (Tutup Hari), alur layar penuh: Tutup Hari, Cek saldo, Hari tertutup, Selamat datang kembali |
| **Catatan** | Semua uang masuk dan keluar | Sub-navigasi: Transaksi · Perlu ditinjau · Rekening |
| **+ Catat** (tengah) | Aksi pencatatan | Catat cepat, Transfer, Scan, Teks, Impor |
| **Jalur** | Menuju bebas finansial | Sub-navigasi: Peta · Tujuan · Anggaran · Utang · Kekayaan |
| **Capaian** | Level, misi, hadiah | Hub baru: level, Peti, Misi, Liga, Teman streak, Lencana, Streak, Karakter |
| **Profil** | Lewat avatar kanan atas | Akun, Sumber otomatis, Pengingat, Fitur lanjutan, Mode gelap |

Aturan: setiap halaman punya **satu tab induk**; halaman tab memakai header seragam (judul besar + satu kalimat tujuan + sub-navigasi); halaman dalam memakai tombol kembali
dan tetap menampilkan tab induknya; alur layar penuh (Tutup Hari, perayaan, onboarding) tanpa bilah tab. Tab aktif ditandai ikon dalam pil dan label tebal; tab lain berkontras
lebih tinggi. Diagramnya ada di halaman **Diagram** pada file Figcraft ("Arsitektur navigasi v5").
Ini hipotesis desain; belum diuji dengan pengguna (uji pohon navigasi atau uji lima detik masih disarankan).

## 9. Fitur sebar dari mulut ke mulut (v6)

Pertanyaan pemilik: fitur apa yang membuat produk menyebar dari mulut ke mulut; idenya share point dan forum diskusi. Penilaian dan keputusan:

| Ide | Keputusan | Alasan |
|---|---|---|
| Berbagi pencapaian | **Dirancang** sebagai kartu tanpa nominal (W-01) | Orang membagikan yang membuatnya terlihat baik, bukan angka uang |
| "Share point" | **Tidak** sebagai poin yang bisa ditukar | Poin bernilai uang membuat orang mengejar poin, bukan kebiasaan; bertentangan dengan prinsip XP |
| Ajak teman | **Dirancang** dengan hadiah dua arah berupa kosmetik dan pembeku streak (W-02) | Ada alasan alami mengajak; hadiah cair setelah teman menutup hari pertama |
| Cerita Uangku | **Dirancang** sebagai 4 kartu cerita bulanan (W-03) | Momen yang ditunggu; nominal disembunyikan |
| Forum diskusi terbuka | **Ditunda** | Cold start, risiko ajakan investasi bodong, biaya moderasi, risiko data pribadi dan regulasi |
| Pengganti forum | **Dirancang**: grup kecil tertutup (W-04, W-05), template (W-06), tanya jawab terkurasi (W-07) | Sosial yang dijaga dan murah dimoderasi |

Aturan: yang dibagikan hanya pencapaian kebiasaan; hadiah bukan uang; tidak ada impor kontak; semua opt-in dan bisa dimatikan; grup hanya menampilkan status hari tertutup.
Eksperimen [Hipotesis]: H-N kartu bagikan dipakai sebagian pengguna aktif; H-O undangan dengan hadiah dua arah menaikkan pengguna baru yang menutup hari pertama; H-P Cerita Uangku
dibagikan lebih sering daripada kartu biasa; H-Q grup kecil menaikkan retensi anggotanya. **Tidak ada angka efek viral yang diklaim**; semua belum diuji.
Belum diketahui: apakah segmen sasaran senang membagikan pencapaian keuangan, kanal berbagi yang paling dipakai, dan kesiapan hukum untuk fitur sosial (perlu tinjauan UU PDP).
