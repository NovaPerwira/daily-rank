# 02 · Target market — Daily Rank

Status: **DRAFT v0.1 (2026-11-01)**. Semua angka pasar di bawah memakai label bukti:

- **[Sumber]**: angka dari publikasi yang tercantum di `README.md` §Sumber (dibaca langsung 2026-11-01).
- **[Hitung]**: aritmetika saya dari angka [Sumber]. Rumusnya ditulis supaya bisa dicek.
- **[Asumsi]**: angka pilihan saya. **Belum diukur.** Ganti dengan data begitu ada.
- **[Hipotesis]**: pernyataan tentang perilaku pengguna yang harus diuji (§7).

Dokumen ini sengaja memisahkan fakta dari tebakan. Jangan mengutip bagian [Asumsi] sebagai data pasar.

---

## 1. Konteks pasar (fakta)

| Fakta | Nilai | Label |
|---|---|---|
| Pengguna internet Indonesia 2024 | 221.563.479 dari 278.696.200 penduduk (penetrasi 79,5%) | [Sumber] APJII 2024 |
| Gen Z (lahir 1997–2012): penetrasi dan kontribusi | 87,02% dan 34,40% dari total pengguna | [Sumber] APJII 2024 |
| Milenial (lahir 1981–1996): penetrasi dan kontribusi | 93,17% dan 30,62% | [Sumber] APJII 2024 |
| Urban vs rural pengguna internet | 69,5% / 30,5% | [Sumber] APJII 2024 |
| Literasi keuangan nasional | 65,43% (2024) → **66,46% (2025)** | [Sumber] SNLIK OJK-BPS |
| Inklusi keuangan nasional | 75,02% (2024) → **80,51% (2025)** | [Sumber] SNLIK OJK-BPS |
| Literasi menurut umur 2025 | 26–35 th: 74,04% · 18–25 th: 73,22% · 36–50 th: 72,05% · 15–17 th: 51,68% · 51–79 th: 54,55% | [Sumber] SNLIK 2025 |
| Inklusi menurut umur 2025 | 18–25 th: 89,96% · 26–35 th: 86,10% · 36–50 th: 85,81% | [Sumber] SNLIK 2025 |
| Perkotaan vs perdesaan 2025 (literasi / inklusi) | 70,89% / 83,61% vs 59,60% / 75,70% | [Sumber] SNLIK 2025 |
| Pasar modal: literasi / inklusi | 17,78% / 1,34% | [Sumber] SNLIK 2025 |
| Fintech lending: literasi / inklusi | 24,90% / 4,40% | [Sumber] SNLIK 2025 |
| Perbankan: literasi / inklusi | 65,50% / 70,65% | [Sumber] SNLIK 2025 |

Yang bisa disimpulkan dengan aman:

1. **Basis pengguna digital besar dan muda.** Gen Z + Milenial = 34,40% + 30,62% = **65,02%** dari pengguna internet [Hitung].
2. **Kelompok 18–35 sudah terhubung ke sistem keuangan** (inklusi 86–90%) **dan literasinya tertinggi** (73–74%). Mereka bisa memakai
   alat bantu keuangan; mereka bukan kelompok yang harus diajari dari nol soal rekening.
3. **Jurang literasi ada di produk lanjutan, bukan di perbankan dasar:** pasar modal 17,78% dan fintech lending 24,90% jauh di bawah
   perbankan 65,50%. Itu peluang edukasi, sekaligus area paling diatur (lihat `05-risiko-kepatuhan.md` §3).
4. **Perkotaan lebih siap daripada perdesaan** (selisih literasi sekitar 11 poin). Mulai dari kota.

Yang **tidak** bisa disimpulkan dari data ini: berapa banyak orang yang mau mencatat uang mereka, berapa yang mau membayar, dan
seberapa tinggi pangsa Android. Itu semua butuh data lain (lihat §6 dan §7).

## 2. Segmen

Kriteria memilih segmen pembuka: (a) sudah punya penghasilan sendiri, (b) memakai rekening dan e-wallet, (c) punya masalah
yang terasa tiap bulan, (d) mudah dijangkau di kanal digital, (e) tidak memerlukan modul yang diatur ketat.

| Segmen | Umur / ciri | Persona PRD | Cocok sebagai pembuka? | Alasan |
|---|---|---|---|---|
| **A. Karyawan muda urban** | 22–35 th, gaji tetap + kadang sampingan, kota besar | P2 (juga P7) | **Ya (beachhead)** | Literasi dan inklusi tertinggi; masalah bulanan jelas (arus kas, dana darurat); ada rekening gaji dan e-wallet untuk dicatat |
| **B. Mahasiswa dan fresh graduate** | 18–25 th, uang saku atau gaji pertama | P1 | Sekunder | Mudah dijangkau, tapi daya bayar rendah dan transaksi kecil; bagus untuk pertumbuhan organik |
| **C. Freelancer dan side-hustler** | 25–40 th, penghasilan tidak tetap | P3 | Sekunder (fase 2) | Butuh sumber penghasilan majemuk (M6); nilai tinggi, tapi fitur lanjutannya belum siap |
| **D. Investor pemula** | 25–40 th, mulai reksa dana/saham | P6 | Nanti | Area teratur (POJK 6/2026); modul belum ada |
| **E. Trader, pemilik usaha** | – | P4, P5 | Tidak sekarang | Modul bisnis dan trading opsional (M9, M10) |

**Keputusan yang diusulkan:** segmen A sebagai beachhead, segmen B sebagai saluran pertumbuhan organik. Ini **hipotesis** sampai
wawancara §7 selesai.

## 3. Persona (fiktif, untuk memandu desain; bukan data riset)

> Semua persona di bawah rekaan. Nama dan angka tidak berasal dari orang sungguhan. Ganti dengan temuan wawancara.

### Dina, 27, staf pemasaran di Jakarta (segmen A) [Hipotesis]
- **Situasi:** gaji tetap bulanan, kadang proyek sampingan, bayar kos, cicilan kartu kredit, e-wallet untuk harian.
- **Pekerjaan yang ingin diselesaikan:** "Tahu kenapa gajiku habis sebelum tanggal 25, dan mulai menabung tanpa merasa menderita."
- **Rasa sakit:** uang tersebar di bank, e-wallet, dan kartu; tidak tahu total kekayaan bersih; mencatat manual melelahkan.
- **Alternatif sekarang:** catatan di ponsel, spreadsheet, atau tidak mencatat; aplikasi pencatat yang ditinggalkan.
- **Pemicu mencoba:** gaji habis lebih cepat, ada tagihan besar, atau teman membagikan pencapaian.
- **Keberatan:** "Repot", "data keuanganku aman?", "nanti hanya dipakai seminggu".
- **Yang pertama ditunjukkan:** catat dalam dua ketukan, Beranda dengan kekayaan bersih jujur, tangkapan notifikasi (Android) tanpa menyimpan teks mentah.

### Raka, 21, mahasiswa (segmen B) [Hipotesis]
- **Situasi:** uang saku dan kerja paruh waktu; transaksi kecil lewat e-wallet.
- **Pekerjaan:** "Uang sakuku cukup sampai akhir bulan; punya tabungan pertama."
- **Rasa sakit:** pengeluaran kecil menumpuk; tidak ada kebiasaan menabung.
- **Pemicu:** tantangan dengan teman, streak, rank. **Keberatan:** tidak mau bayar; bosan cepat.
- **Yang pertama ditunjukkan:** quest harian ringan, streak, peringkat opt-in.

### Sari, 31, desainer freelance (segmen C) [Hipotesis]
- **Situasi:** beberapa klien, pembayaran tidak teratur, kadang telat.
- **Pekerjaan:** "Tahu berapa penghasilanku yang stabil dan berapa dana darurat yang aman."
- **Rasa sakit:** bulan gemuk dan bulan kurus; tidak tahu konsentrasi penghasilan.
- **Yang pertama ditunjukkan:** sumber penghasilan, konsentrasi dan stabilitas (M6). Modul bisnis nanti.

## 4. Ukuran pasar: model, bukan ramalan

Rumus (setiap tahap menyaring tahap sebelumnya):

```
Pengguna internet 2024                                  = 221.563.479                        [Sumber]
× pangsa Gen Z + Milenial (34,40% + 30,62% = 65,02%)    = 144.060.574                        [Hitung]
× porsi yang mengelola uang sendiri (a)                 → pasar yang bisa dilayani (TAM)
× porsi Android (b)                                     → bisa dijangkau di Android dulu (iOS tanpa tangkap notifikasi, D-12)
× porsi yang berminat mencatat/mengatur uang secara digital (c) → SAM
× porsi yang direbut dalam 24 bulan (d)                 → SOM (target, bukan prakiraan)
```

| Skenario | (a) mengelola uang | (b) Android | (c) berminat | **SAM** | (d) direbut | **SOM** |
|---|---|---|---|---|---|---|
| Konservatif | 30% | 85% | 5% | **1,84 juta** | 0,1% | **≈ 1.800** |
| Dasar | 40% | 90% | 10% | **5,19 juta** | 0,2% | **≈ 10.400** |
| Optimistis | 50% | 92% | 15% | **9,94 juta** | 0,3% | **≈ 29.800** |

Semua nilai (a)–(d) adalah **[Asumsi]**; saya tidak menemukan sumber untuk pangsa Android di segmen ini, porsi yang berminat, atau
laju akuisisi. Cara membacanya:

- **Target "ribuan pengguna" = ≈ 0,1% dari SAM dasar.** Artinya ukuran pasar *bukan* batasan. Batasannya adalah akuisisi,
  aktivasi, dan retensi.
- Angka pengguna internet mencakup usia 14+ untuk Gen Z, jadi TAM sedikit terlalu tinggi; itu sebabnya (a) dibuat hati-hati.
- Perbarui tabel ini setelah §7 (wawancara dan uji landing page) memberi nilai nyata untuk (a), (c), (d).

## 5. Pesaing dan alternatif

Data pesaing di bawah dikumpulkan dari pencarian web sekunder; **angka bisa usang**. Verifikasi di toko aplikasi sebelum dipakai di
dokumen yang dilihat pihak luar.

| Alternatif | Apa | Yang terlihat | Label |
|---|---|---|---|
| **Money Lover** | Pencatat dan anggaran global | Google Play 5 juta+ unduhan, 4,1 dari 208 ribu ulasan; mengaku dipercaya 10 juta+ pengguna; App Store ID peringkat #190 Keuangan | [Sumber] sekunder |
| **Spendee** | Pencatat dengan fitur bersama | 1–3 juta unduhan (sumber saling bertentangan) | [Sumber] sekunder, tidak pasti |
| **Finansialku** | Buatan Indonesia, fokus edukasi finansial | Tidak ada angka pengguna | [Sumber] sekunder |
| **Wallet (BudgetBakers)** | Pencatat global | Tidak ada angka | [Sumber] sekunder |
| Lainnya yang disebut | Monefy, Money Manager, Sribuu, Sepran, BukuWarung (pembukuan usaha), AndroMoney, Moneon, UangKu | – | [Sumber] sekunder |
| **Aplikasi bawaan bank/e-wallet** | Ringkasan pengeluaran di aplikasi masing-masing | Tidak diteliti di sini | **Belum diverifikasi** |
| **Spreadsheet, catatan ponsel, tidak mencatat** | Pesaing terbesar sebenarnya | – | [Hipotesis] |

Pelajaran yang aman ditarik:
- Kategori ini ramai dan sudah punya pemain besar. **Kita tidak menang dengan "satu lagi pencatat"**. Kita menang jika angkanya
  lebih bisa dipercaya, pencatatannya lebih ringan (notifikasi), dan kebiasaannya bertahan.
- Pesaing terbesar kemungkinan adalah **tidak mencatat sama sekali**, jadi aktivasi (transaksi pertama dalam 60 detik) adalah pertarungan utamanya.

## 6. Posisi dan diferensiasi

**Pernyataan posisi:** *Untuk karyawan muda urban yang ingin tahu ke mana uangnya pergi, Daily Rank adalah pencatat keuangan
yang menghitung dengan jujur dan menjaga kebiasaan lewat peringkat yang adil, dengan data yang tetap di ponsel secara
bawaan.*

| Dimensi | Janji | Bukti yang harus ada sebelum diklaim publik |
|---|---|---|
| Angka jujur | Transfer bukan pengeluaran; fakta dan perkiraan dibedakan | Invarian dites [Kode]; tampilkan label "Tercatat/Perkiraan" di semua layar |
| Mencatat ringan | Dua ketukan; tangkap notifikasi | Ukur waktu ke transaksi pertama; registry sumber diverifikasi dengan sampel nyata (belum ada) |
| Kebiasaan adil | Peringkat dari konsistensi, bukan kekayaan | Aturan XP di server; tidak ada hadiah untuk risiko [Kode] |
| Privasi | Lokal secara bawaan, tanpa teks notifikasi mentah | Audit log dan kebijakan privasi; tinjauan UU PDP |

Kenapa kita **bisa kalah:** pesaing besar punya jangkauan dan merek; pencatatan manual tetap melelahkan; tangkap notifikasi hanya
Android dan bergantung pada format yang bisa berubah; peringkat bisa terasa kekanak-kanakan bagi sebagian orang dewasa
(persona Guardian dan Strategist harus punya mode tenang).

## 7. Rencana validasi (sebelum investasi besar)

Tujuan: mengganti [Asumsi] dan [Hipotesis] dengan data. Ambang di bawah adalah **usulan saya [Asumsi]**, bukan standar.

| # | Hipotesis | Cara uji | Dianggap terbukti jika | Jika gagal |
|---|---|---|---|---|
| H1 | Segmen A tidak tahu berapa yang benar-benar ia tabung bulan ini | 20 wawancara 30 menit, tanya angkanya lalu bandingkan dengan mutasi | ≥ 14 dari 20 meleset > 20% atau tidak tahu | Ganti sudut pesan: dari "ke mana uangnya" ke masalah yang ternyata utama |
| H2 | Mereka berhenti mencatat karena repot, bukan karena tidak peduli | Pertanyaan yang sama di wawancara H1 | Alasan "repot/lupa" mendominasi | Perkuat otomatisasi (impor, notifikasi) sebelum gamifikasi |
| H3 | Pencatatan dua ketukan menghasilkan kebiasaan | Beta tertutup 30–50 orang, ukur WAR dan D7 | D7 lebih baik dari kebiasaan mereka sebelumnya (nyatakan baseline di awal) | Selidiki titik gugur di funnel |
| H4 | Tangkap notifikasi mengurangi beban pencatatan | A/B di beta Android: dengan dan tanpa | Rata-rata transaksi tercatat per minggu lebih tinggi tanpa kenaikan koreksi | Tunda perluasan registry sumber |
| H5 | Ada kelompok yang mau membayar | Uji harga (Van Westendorp) dan pra-pendaftaran Premium | Cukup responden mau di kisaran harga yang menutup biaya (lihat `03-model-bisnis.md`) | Ubah paket atau cari model lain |
| H6 | Peringkat tidak membuat orang mengejar nominal | Ulas perilaku di beta: apakah ada manipulasi atau tekanan | Tidak ada pola mencatat palsu untuk XP; keluhan tekanan rendah | Longgarkan peringkat; fokus streak pribadi |

Keluaran: laporan 2 halaman per hipotesis, disimpan di `blueprint/riset/` (folder dibuat saat ada hasil), dan angka (a)–(d)
di §4 diperbarui.
