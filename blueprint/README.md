# Blueprint Daily Rank

Status: **DRAFT v0.1 (2026-11-01)**. Folder ini menjawab pertanyaan *"produk apa ini, untuk siapa, bagaimana ia hidup, dan apa
risikonya"*, di atas dokumen teknis yang sudah ada. Dokumen teknis tidak diulang di sini; ia ditautkan.

## Isi

Semua dokumen di folder ini juga ada di dalam satu file desain: halaman **Blueprint** pada `ux/design-v2/Daily-Rank.figcraft` (sumber utamanya tetap file markdown di sini).

| # | Dokumen | Menjawab |
|---|---|---|
| 01 | [Fondasi produk](01-fondasi.md) | Masalah, visi, nilai, pilar, non-goals, keunggulan (dinilai jujur), metrik utama, identitas |
| 02 | [Target market](02-target-market.md) | Data pasar bersumber, segmen, persona, ukuran pasar (model), pesaing, posisi, rencana validasi |
| 03 | [Model bisnis](03-model-bisnis.md) | Freemium yang adil, harga (hipotesis), ekonomi per pengguna (rumus), biaya, risiko |
| 04 | [Go-to-market dan fase rilis](04-go-to-market.md) | Strategi, gerbang tiap fase, pesan, kanal, aktivasi, daftar periksa toko, KPI |
| 05 | [Risiko, privasi, kepatuhan](05-risiko-kepatuhan.md) | UU PDP, POJK 6/2026, toko aplikasi, model ancaman, runbook insiden, daftar risiko |
| 06 | [Peta fitur dan alur logika](06-peta-fitur-dan-alur.md) | Daftar fitur dan saklarnya, alur notifikasi/impor/Web3/AI/kebiasaan (diagram Mermaid) |
| 07 | [Diagram Activity dan DFD](07-diagram-activity-dfd.md) | 8 Activity diagram (swimlane) dan DFD Level 0, 1, 2; cara membaca simbol |
| 08 | [Kritik dan rekomendasi fitur](08-kritik-dan-rekomendasi-fitur.md) | Penilaian kritis atas tujuan "lupa dan malas mencatat": Tutup Hari, streak pemaaf, dua jalur rank, triase fitur, eksperimen |
| 09 | [Blueprint v3 Tutup Hari dan DFD](09-blueprint-v3-tutup-hari-dan-dfd.md) | Rancangan yang menerapkan 08: Hari Tertutup, dua jalur rank, data dan API usulan, DFD Level 1 dan dua Level 2 (v3), gerbang kerja |
| 10 | [Alasan masuk dan sistem gamifikasi](10-alasan-masuk-dan-gamifikasi.md) | Diagnosis "gamifikasi kurang terasa dan alasan masuk kurang", tangga nilai, onboarding 6 langkah, XP, level, peti, liga, teman, aturan etika, eksperimen |
| – | [Arsitektur skala dan keandalan](../architecture/scale-and-reliability.md) | Kapasitas untuk ribuan pengguna, temuan kode, perbaikan, rencana uji beban |

Dokumen yang sudah ada dan tetap menjadi sumber kebenaran masing-masing: `product/PRD.md` (persyaratan),
`architecture/architecture.md`, `architecture/financial-data-model.md` (definisi uang), `API/API_CONTRACT.md`,
`database/schema.md`, `database/RLS.md`, `ux/navigation-and-screens.md`, `implementation/ROADMAP.md`,
`implementation/FEATURE_STATUS.md`.

## Cara membaca label bukti

| Label | Arti |
|---|---|
| **[Sumber]** | Dari publikasi di daftar sumber di bawah, dibaca 2026-11-01 |
| **[Kode]** | Terbaca di repo atau dibuktikan tes yang dijalankan |
| **[Hitung]** | Aritmetika dari angka [Sumber]; rumus ditulis |
| **[Asumsi]** | Angka pilihan saya, **belum diukur**; ganti dengan data |
| **[Hipotesis]** | Perlu divalidasi dengan pengguna sungguhan |
| **[Verifikasi]** / **[Verifikasi hukum]** | Fakta eksternal dari ingatan saya, belum saya periksa; cek sebelum dipakai |

## Yang sudah dibuktikan dan yang belum

| Dibuktikan (dijalankan) | Belum dibuktikan |
|---|---|
| 113 tes SQL lulus (98 sebelumnya + 15 tes baru untuk migrasi `20261016000000_scale_hardening` (indeks, RLS, leaderboard, `monthly_cashflow`, perbaikan keamanan, rollback)) | Perilaku di proyek Supabase sungguhan, rencana kueri pada data besar, uji beban |
| 12 tes Dart lulus untuk `LeaderboardRepository` dan `CashflowApi`; analyzer bersih pada kode baru | Performa di perangkat nyata; layar Beranda/Transaksi masih memuat semua transaksi |
| Celah `seed_daily_financial_todos` terbukti pada fungsi lama (A membuat 5 baris untuk B; pemanggil anonim diizinkan) dan tertutup pada versi baru | Semua klaim pasar kecuali angka [Sumber]; seluruh asumsi harga, konversi, dan churn |
| Angka OJK, APJII, UU PDP, dan POJK 6/2026 dibaca dari sumber | Penerapan hukum ke Daily Rank (perlu penasihat) |

## Keputusan yang menunggu Anda

| # | Keputusan | Dokumen | Rekomendasi |
|---|---|---|---|
| K-1 | Arah visual: lanjut template Finology (pekerjaan berjalan di working tree) atau desain baru `ux/design-v2/` | 01 §10 | Pilih satu; jangan campur |
| K-2 | Segmen pembuka: karyawan muda urban 22–35 | 02 §2 | Setuju, lalu validasi 20 wawancara |
| K-3 | Harga Premium | 03 §3 | Tunda sampai uji harga di beta |
| K-4 | Tinjauan hukum: UU PDP, POJK 6/2026, kebijakan Play | 05 | Sebelum beta terbuka |
| K-5 | Nasib Life RPG Pack dan fitur web3 | 01 §10, 05 §3 | Tahan fokus ke keuangan; sembunyikan web3 |
| K-6 | Membuat proyek **staging** Supabase untuk menerapkan migrasi dan uji beban | architecture/scale-and-reliability §5 | Ya, sebelum beta tertutup |

## Sumber

Dibaca langsung atau lewat pencarian pada 2026-11-01. Angka bisa diperbarui penerbitnya; cek ulang sebelum dipakai di dokumen publik.

**Literasi dan inklusi keuangan**
- [OJK dan BPS umumkan hasil SNLIK 2025](https://ojk.go.id/id/berita-dan-kegiatan/siaran-pers/Pages/OJK-dan-BPS-Umumkan-Hasil-Survei-Nasional-Literasi-Dan-Inklusi-Keuangan-SNLIK-Tahun-2025.aspx): literasi 66,46%, inklusi 80,51%, rincian umur, wilayah, sektor.
- [OJK: Survei Nasional Literasi dan Inklusi Keuangan 2024](https://ojk.go.id/id/berita-dan-kegiatan/publikasi/Pages/Survei-Nasional-Literasi-dan-Inklusi-Keuangan-(SNLIK)-2024.aspx) dan [siaran pers 2024](https://ojk.go.id/id/berita-dan-kegiatan/siaran-pers/Pages/OJK-dan-BPS-Umumkan-Hasil-Survei-Nasional-Literasi-dan-Inklusi-Keuangan-Tahun-2024.aspx): literasi 65,43%, inklusi 75,02%.

**Pengguna internet**
- [APJII: pengguna internet Indonesia 2024 tembus 221 juta](https://apjii.or.id/berita/d/apjii-jumlah-pengguna-internet-indonesia-tembus-221-juta-orang): 221.563.479 jiwa, penetrasi 79,5%, Gen Z dan milenial.
- [CNN Indonesia: survei APJII](https://www.cnnindonesia.com/teknologi/20240131152906-213-1056781/survei-apjii-pengguna-internet-indonesia-tembus-221-juta-orang) dan [Komite.id](https://www.komite.id/2024/02/06/hasil-survei-apjii-pengguna-internet-di-indonesia-tembus-221-juta-mendominasi-gen-z/): kontribusi per generasi.

**Pelindungan data pribadi**
- [UU No. 27 Tahun 2022 tentang Pelindungan Data Pribadi](https://www.datahukum.com/peraturan/UU_27_Tahun_2022.html)
- [Verihubs: isi pasal, sanksi, kewajiban](https://verihubs.com/blog/uu-perlindungan-data-pribadi) dan [YAP Legal: kewajiban perusahaan](https://yaplegal.id/faq/apa-kewajiban-perusahaan-berdasarkan-uu-perlindungan-data-pribadi)

**Informasi sektor jasa keuangan**
- [OJK: siaran pers POJK 6/2026 (SP 118/DKPU/OJK/VI/2026)](https://ojk.go.id/id/berita-dan-kegiatan/siaran-pers/Documents/Pages/POJK-6-Tahun-2026-Perilaku-Penyampai-Informasi-Sektor-Jasa-Keuangan-Financial-Influencer/SP%20118%20Lindungi%20Masyarakat%2C%20OJK%20Terbitkan%20Aturan%20Tentang%20Penyampai%20Informasi%20Sektor%20Jasa%20Keuangan%20%28Financial%20Influencer%29.pdf)
- [TICMI: POJK 6/2026](https://www.ticmi.co.id/berita/pojk-no-6-tahun-2026-wajib-sertifikasi-bagi-penasihat-investasi-finfluencer) dan [Bareksa](https://www.bareksa.com/berita/saham/2026-06-24/ojk-atur-influencer-investasi-rekomendasi-saham-kini-wajib-punya-izin-dan-ungkap-komisi/amp)

**Pesaing (sumber sekunder, bisa usang)**
- [Money Lover di Google Play](https://play.google.com/store/apps/details?id=com.bookmark.money&hl=en_US) dan [App Store Indonesia](https://apps.apple.com/id/app/money-lover-catatan-keuangan/id486312413?l=id)
- [Zhaya.id: aplikasi pencatat keuangan 2026](https://zhaya.id/5-aplikasi-pencatat-keuangan-pribadi-gratis-terbaik-di-android-2026/) (harga Premium, satu sumber) dan [Easycash](https://easycash.id/blog/10-aplikasi-pencatat-keuangan-terbaik-2026)

## Pemeliharaan

Perbarui dokumen ini setiap kali: hasil wawancara/beta masuk (ganti [Asumsi] dengan data), aturan berubah, atau keputusan K-1…K-6 diambil.
Catat keputusan di `architecture/architecture.md` §13 (keputusan teknis) atau di tabel ini (keputusan produk).
