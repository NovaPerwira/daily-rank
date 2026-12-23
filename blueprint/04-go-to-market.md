# 04 · Go-to-market dan fase rilis — Daily Rank

Status: **DRAFT v0.1 (2026-11-01)**. Label bukti: **[Kode]**, **[Asumsi]**, **[Hipotesis]**, **[Verifikasi]** (lihat `03-model-bisnis.md`).
Tidak ada tanggal kalender di sini: fase dibuka oleh **gerbang** (kondisi yang harus benar), bukan oleh waktu.

---

## 1. Strategi dalam tiga kalimat

1. **Mulai dari satu segmen**: karyawan muda urban 22–35 tahun (`02-target-market.md` §2), dengan mahasiswa sebagai kanal tumbuh organik.
2. **Buktikan kebiasaan sebelum membeli pertumbuhan**: retensi dan aktivasi dibuktikan di beta kecil; iklan berbayar baru menyusul
   setelah batas CAC (`03-model-bisnis.md` §4) jelas.
3. **Bangun kepercayaan dulu**: angka jujur, privasi jelas, tanpa janji keuntungan. Kepercayaan lebih mahal dibangun ulang
   daripada dibangun.

## 2. Fase rilis dan gerbangnya

| Fase | Ukuran | Fokus | Milestone teknis (`implementation/ROADMAP.md`) |
|---|---|---|---|
| **0. Alpha pribadi** | 5–10 orang dekat | Menemukan bug besar dan titik bingung; wawancara H1–H2 | M0 (fondasi, CI), M1, M2, M3 (transaksi dan transfer: inti kebenaran) |
| **1. Beta tertutup** | 30–50 orang segmen A dan B, undangan | Mengukur aktivasi dan D7 (H3); uji tangkap notifikasi di perangkat nyata (H4) | M4 (Beranda, tujuan), M5 tahap awal (impor), M8 ringan (tinjauan mingguan) |
| **2. Beta terbuka** | 500 – 5.000 | Skala, dukungan, uji harga (H5), kualitas data | M5 selesai, M6, M7, M12 sebagian (uji beban, keamanan) |
| **3. Peluncuran publik** | tanpa batas | Pertumbuhan terukur, iOS/web menyusul | M8 selesai, M12 selesai |

### Gerbang pembuka tiap fase (semua harus benar)

**Alpha → Beta tertutup**
- CI hijau di checkout bersih; satu perintah mereproduksi angka di `FEATURE_STATUS.md` (gerbang M0).
- Proyek **staging** Supabase terpisah dari produksi dan migrasi diterapkan di sana (`architecture/scale-and-reliability.md` O-2).
- Tidak ada selisih rekonsiliasi dan tidak ada baca silang antar-pengguna pada uji staging.
- Kebijakan privasi dan syarat layanan versi awal ada, dan alur hapus akun serta ekspor data berfungsi.
- Backfill M3 diuji pada salinan data nyata dengan laporan sebelum/sesudah (`ROADMAP.md` M3).

**Beta tertutup → Beta terbuka**
- Baseline WAR, D7, D30 terukur dan dicatat (nilai target ditetapkan setelah ada baseline; `01-fondasi.md` §7).
- Tinjauan hukum selesai (K-4): UU PDP, POJK 6/2026, kebijakan Google Play untuk akses notifikasi **[Verifikasi]**.
- Uji beban 5× puncak diharapkan lulus (`scale-and-reliability.md` §6) dengan hasil dicatat.
- Pemantauan crash dan latensi aktif; pusat bantuan dan jalur dukungan ada.

**Beta terbuka → Peluncuran publik**
- Retensi D30 stabil di atas baseline beta tertutup pada kohort lebih besar.
- Sesi bebas-crash dan laju error money-write memenuhi §4 `scale-and-reliability.md`.
- Hasil uji harga sudah dipakai untuk menetapkan Premium (K-3); penagihan diuji di toko.
- Uji penetrasi dan tinjauan keamanan selesai (`05-risiko-kepatuhan.md` §6).

## 3. Pesan

### Pesan inti
> **"Ketahui ke mana uangmu pergi. Mulai dari dua ketukan."**
> *Angka yang jujur. Data tetap di ponselmu. Peringkat dari konsistensi, bukan dari besar uangmu.*

### Pesan per segmen [Hipotesis; uji dengan wawancara]
| Segmen | Sudut pesan | Contoh judul |
|---|---|---|
| A. Karyawan muda | Gaji habis sebelum waktunya, mulai menabung tanpa tersiksa | "Gaji habis tanggal 20? Lihat ke mana perginya dalam seminggu." |
| B. Mahasiswa | Uang saku cukup, tantangan bersama teman | "Tantang temanmu: siapa paling konsisten mencatat minggu ini?" |
| C. Freelancer | Penghasilan tidak tetap jadi terbaca | "Bulan gemuk dan bulan kurus: tahu berapa penghasilan stabilmu." |

### Batas pesan (wajib; sejalan dengan POJK 6/2026 dan prinsip produk)
- **Jangan** menjanjikan keuntungan, kekayaan, atau tanggal bebas finansial. Perkiraan selalu berlabel "Perkiraan, bukan janji".
- **Jangan** merekomendasikan produk pasar modal atau menyebut nama produk investasi tertentu sebagai saran. Edukasi umum saja.
- **Jangan** memakai testimoni berisi angka uang yang bisa terbaca sebagai hasil yang dijanjikan.
- **Ungkapkan** hubungan, komisi, atau afiliasi pada kemitraan dengan kreator atau lembaga (`05-risiko-kepatuhan.md` §3).
- **Jangan** menampilkan nominal uang pengguna di materi bagikan (lihat §5).

## 4. Kanal (urut prioritas untuk fase 1–2)

| Kanal | Cara | Biaya | Kenapa | Label |
|---|---|---|---|---|
| **Konten pendek organik** | Video 20–45 detik tentang kebiasaan uang harian; tampilkan cara mencatat dalam dua ketukan | Waktu | Gen Z dan milenial mendominasi pengguna internet (65% [Hitung]); biaya rendah | [Hipotesis] |
| **Komunitas** | Grup finansial pribadi, forum, komunitas kampus; berbagi templat dan cerita, bukan iklan | Waktu | Kepercayaan berasal dari rekomendasi sesama | [Hipotesis] |
| **Duta kampus** | 5–10 mahasiswa menjalankan tantangan streak di kampusnya | Hadiah kecil non-uang (kosmetik) | Segmen B; jaringan rujukan alami | [Hipotesis] |
| **Rujukan dalam aplikasi** | Undang teman: keduanya mendapat 7 hari Premium (bukan XP, bukan uang) | Kecil | Pertumbuhan dengan biaya terbatas | [Hipotesis] |
| **ASO (optimasi toko)** | Kata kunci Indonesia: "catatan keuangan", "pencatat pengeluaran", "atur uang", "budget"; tangkapan layar jujur | Waktu | Jalur penemuan paling murah | [Hipotesis] |
| **Kemitraan edukator** | Edukator keuangan yang patuh POJK 6/2026 memakai aplikasi di materinya | Waktu / bagi hasil bila ada | Kredibilitas; **wajib ungkap hubungan** | [Hipotesis] |
| **Iklan berbayar** | Hanya setelah batas CAC dan retensi terbukti | Variabel | Kanal berbayar tidak balik modal bila CAC jauh di atas ±Rp 4.000 per pengguna aktif pada asumsi `03-model-bisnis.md` §4 | [Asumsi] |

## 5. Aktivasi dan retensi

**Aktivasi** (musuh utama: tidak pernah mencatat): satu tujuan, *transaksi pertama dalam 60 detik* setelah setup (PRD §4.1).
- Setup bisa dilewati seluruhnya; Beranda kosong tetap jujur dan menawarkan satu tindakan (`ux/navigation-and-screens.md` §6).
- Tombol tengah (+) selalu satu ketukan; ingat akun dan kategori terakhir.

**Lingkar kebiasaan** (hanya perilaku sehat; `01-fondasi.md` §3):
```
pemicu (pengingat/notifikasi tertangkap) → catat 2 ketukan → umpan balik kecil (toast XP, bukan layar penuh)
  → ringkasan hari/minggu → tinjauan mingguan 2 menit → langkah berikutnya
```

**Pengingat berdasarkan persona** (nada, bukan frekuensi paksa): Guardian lembut · Strategist ringkas · Explorer penasaran ·
Challenger kompetitif. Pengguna bisa mematikan semuanya.

**Garis waktu pesan dalam aplikasi** [Hipotesis; uji]: H0 selesai setup · H1 pengingat catat pertama · H3 ajak tinjau antrean ·
H7 tinjauan mingguan pertama · H14 tawarkan tujuan pertama.

**Berbagi tanpa membocorkan uang:** kartu bagikan hanya menampilkan **rank, streak, dan pencapaian**, tidak pernah nominal,
saldo, atau nama rekening (selaras leaderboard yang sudah anonim opsional [Kode]).

## 6. Persiapan toko dan peluncuran (daftar periksa)

- [ ] Nama tampilan "Daily Rank" diterapkan di label Android, iOS, web, desktop (D-14); ID aplikasi **tidak** diubah.
- [ ] Kebijakan privasi (URL publik) selaras UU PDP dan fitur nyata (tangkap notifikasi, impor, AI, sinkron cloud).
- [ ] Formulir keamanan data Google Play diisi sesuai perilaku nyata aplikasi **[Verifikasi]**.
- [ ] Deklarasi untuk akses notifikasi dan izin sensitif sesuai kebijakan Play saat ini **[Verifikasi]**.
- [ ] Tangkapan layar jujur (data demo berlabel, tanpa angka yang terbaca sebagai janji hasil).
- [ ] Deskripsi toko tanpa klaim keuntungan atau rekomendasi produk investasi.
- [ ] Jalur dukungan (email atau formulir) dan pusat bantuan.
- [ ] Pemantauan crash dan performa aktif; runbook insiden data (pemberitahuan 3×24 jam, `05-risiko-kepatuhan.md` §2).
- [ ] Build rilis diverifikasi (minified, tanpa kunci rahasia di klien; `architecture/architecture.md` §8).

## 7. KPI per fase

| Fase | Pertanyaan yang dijawab | Metrik | Keputusan |
|---|---|---|---|
| 0 Alpha | Apa yang membingungkan atau rusak? | Daftar masalah, waktu ke transaksi pertama | Perbaiki sebelum undang orang asing |
| 1 Beta tertutup | Apakah dua ketukan menjadi kebiasaan? | WAR, D7, aktivasi 60 detik, koreksi impor | Lanjut jika funnel terukur dan tidak ada masalah kebenaran angka |
| 2 Beta terbuka | Apakah kebiasaan bertahan dan ada yang mau bayar? | D30, konversi uji harga, biaya per MAU | Tetapkan harga; putuskan belanja akuisisi |
| 3 Publik | Apakah pertumbuhan sehat? | MAU, churn, LTV/CAC, ulasan toko | Skala atau perbaiki |

Semua target numerik **di-baseline di fase 1**; saya tidak menetapkan angka target di sini karena belum ada data (selaras PRD §7).

## 8. Anggaran

Tidak ada angka rupiah di dokumen ini karena tidak ada dasar. Kerangka keputusan:
1. Hitung batas CAC dari data fase 1–2 (`03-model-bisnis.md` §4).
2. Alokasikan ke kanal berurutan: organik dan rujukan dulu, berbayar hanya bila di bawah batas.
3. Sisihkan anggaran tetap untuk hukum, keamanan, dan infrastruktur sebelum pemasaran.

## 9. Pekerjaan berikutnya (urut, tanpa tanggal)

1. Putuskan arah visual (K-1) supaya materi toko dan konten memakai tampilan final.
2. Rekrut 20 orang segmen A untuk wawancara (H1–H2) sambil menyiapkan staging.
3. Tulis kebijakan privasi dan syarat layanan versi awal; jadwalkan tinjauan hukum (K-4).
4. Siapkan beta tertutup: kanal undangan, formulir umpan balik, pemantauan crash.
5. Rancang uji harga (H5) untuk dijalankan di beta terbuka.
