# 05 · Risiko, privasi, dan kepatuhan — Daily Rank

Status: **DRAFT v0.1 (2026-11-01)**. **Ini bukan nasihat hukum.** Saya merangkum aturan yang relevan dari sumber publik dan
memetakannya ke desain. Semua butir bertanda **[Verifikasi hukum]** harus dikonfirmasi penasihat hukum sebelum beta terbuka
(keputusan K-4; D-05 masih berstatus "default adopted").

Label: **[Sumber]** = dari sumber di `README.md` · **[Kode]** = terbaca di repo · **[Verifikasi hukum]** = dari ingatan saya, belum dicek.

---

## 1. Peta singkat

| Area | Aturan / sumber risiko | Dampak ke Daily Rank | Bagian |
|---|---|---|---|
| Data pribadi | UU No. 27/2022 (UU PDP) | Kita mengolah data keuangan pribadi: itu pusat kepatuhan | §2 |
| Informasi keuangan | POJK No. 6/2026 (sejak 4 Juni 2026) | Konten belajar, profil risiko, simulasi, asisten AI | §3 |
| Toko aplikasi | Kebijakan Google Play / App Store | Akses notifikasi, formulir keamanan data, langganan | §4 |
| Keamanan | Serangan umum + permukaan khusus (impor, OCR, AI, dompet kripto) | Kerahasiaan dan integritas angka | §5–6 |
| Operasional | Satu pengembang, vendor tunggal, skala | Keandalan | §7 |

## 2. Pelindungan data pribadi (UU PDP)

**Fakta dari sumber [Sumber]:**
- UU PDP berlaku sejak 17 Oktober 2022 dengan masa penyesuaian dua tahun. Masa itu berakhir **17 Oktober 2024**; sejak itu semua
  kewajiban dan sanksi mengikat penuh pengendali maupun prosesor data.
- **Pengendali wajib** merekam kegiatan pemrosesan, menjaga kerahasiaan, mengawasi pihak yang terlibat, melindungi dari pemrosesan
  tidak sah, dan menghapus atau mengakhiri pemrosesan dalam kondisi tertentu lalu memberitahu subjek data.
- **Kegagalan pelindungan data:** pengendali wajib memberi tahu subjek data dan lembaga pengawas secara tertulis paling lambat
  **3 × 24 jam** (Pasal 46).
- Pengendali tetap bertanggung jawab bila pihak ketiga yang bekerja sama melanggar.
- Pemrosesan **berskala besar atau data sensitif** wajib didahului penilaian dampak pelindungan data pribadi (DPIA).
- **Sanksi administratif** (Pasal 57): peringatan tertulis, penghentian sementara pemrosesan, penghapusan data, hingga denda
  maksimal **2% dari pendapatan tahunan**. **Sanksi pidana** mencakup pengungkapan (hingga 4 tahun / Rp4 miliar), penggunaan
  (5 tahun / Rp5 miliar), dan pemalsuan (6 tahun / Rp6 miliar) data pribadi.
- Satu sumber menyebut Mahkamah Konstitusi menyatakan kata "dan" di Pasal 53 ayat (1) huruf b bertentangan dengan UUD 1945. Detailnya
  belum saya periksa: **[Verifikasi hukum]**.

**Dugaan yang perlu dikonfirmasi [Verifikasi hukum]:**
- Data keuangan pribadi termasuk kategori data pribadi yang bersifat spesifik (Pasal 4 ayat 2).
- Kewajiban menunjuk pejabat pelindungan data (DPO) bila memenuhi kriteria Pasal 53.
- Hak subjek data (akses, koreksi, penghapusan, penarikan persetujuan, portabilitas) dan batas waktu menanggapi.
- Aturan transfer data lintas negara (Supabase dan penyedia AI bisa berada di luar Indonesia).
- Pembatasan usia: segmen kita 18+; anak butuh persetujuan orang tua. Usulan: syarat layanan menetapkan **18 tahun ke atas**.

### Pemetaan ke desain yang sudah ada [Kode]

| Prinsip | Yang sudah ada | Celah |
|---|---|---|
| Minimisasi data | Teks notifikasi mentah **tidak pernah** disimpan atau diunggah; hanya field ternormalisasi (D-05, `architecture.md` §4.4) | Registry sumber produksi masih kosong |
| Pembatasan tujuan dan persetujuan | Cloud **opsional**, terpisah dari tangkap notifikasi (D-02) | Teks persetujuan dan versi kebijakan belum ditulis |
| Retensi | File impor dihapus setelah 30 hari; idempotency key 7 hari; link ekspor 24 jam (D-05) | **Penjadwal belum ada** (`scale-and-reliability.md` O-6) |
| Hak hapus | Hapus akun menghapus data pengguna dan objek storage seketika; cadangan kedaluwarsa menurut penyedia (REQ-SEC-04) | Fungsi ekspor/hapus belum diverifikasi di perangkat (`FEATURE_STATUS.md`) |
| Hak akses/portabilitas | Ekspor JSON+CSV mesin-bacaan (REQ-SEC-04) | Belum dibangun penuh |
| Keamanan | RLS di tiap tabel; kunci service-role tidak di klien; RPC idempoten | Audit RLS tabel lama belum penuh (M12); perbaikan fungsi `seed_daily_financial_todos` sudah dibuat [Kode] |
| Akuntabilitas | Log audit untuk perubahan ledger | Catatan kegiatan pemrosesan (RoPA) belum ada |
| Pemberitahuan insiden | – | **Runbook belum ada** (§2.1) |

### 2.1 Runbook insiden data (usulan; wajib sebelum beta terbuka)

Batas waktu hukum: pemberitahuan tertulis **≤ 3 × 24 jam** sejak kegagalan pelindungan data (Pasal 46 [Sumber]).

| Jam | Tindakan | Penanggung jawab |
|---|---|---|
| 0–4 | Deteksi dan penahanan: cabut kunci, nonaktifkan jalur terdampak, amankan log | Pemilik teknis |
| 4–24 | Tentukan cakupan: tabel, pengguna, jenis data, periode; kumpulkan bukti | Pemilik teknis + hukum |
| 24–48 | Siapkan pemberitahuan: apa yang terjadi, data apa, risiko, langkah yang diambil, kontak | Pemilik produk + hukum |
| ≤ 72 | Kirim pemberitahuan tertulis ke subjek data dan lembaga pengawas | Pemilik produk |
| Setelahnya | Perbaikan akar masalah, tes regresi (setiap perbaikan keamanan wajib disertai tes), tinjauan pascakejadian | Semua |

Latihan: simulasikan satu skenario (misalnya kebocoran kunci) sebelum beta terbuka.

## 3. Informasi dan edukasi keuangan (POJK No. 6/2026)

**Fakta dari sumber [Sumber]:** POJK 6/2026 tentang Perilaku Penyampai Informasi Sektor Jasa Keuangan ("finfluencer") berlaku sejak
**4 Juni 2026**. Mencakup siapa pun selain pelaku usaha jasa keuangan yang memberi edukasi, promosi, atau rekomendasi produk keuangan.
- Tiga kegiatan dibedakan: **edukasi, pemasaran, rekomendasi**, dan penyampai wajib menyatakan secara terbuka kapasitasnya.
- **Rekomendasi produk pasar modal** harus dilakukan pihak berizin (misalnya penasihat investasi). Rekomendasi tanpa izin tidak boleh.
- **Edukasi umum boleh**, tetapi harus jelas, akurat, jujur, tidak menyesatkan, dan tidak dipakai sebagai dalih menjual produk.
- Dilarang mempromosikan produk atau layanan keuangan yang tidak berizin dan dilarang menjanjikan keuntungan pasti.
- Wajib mengungkap identitas, izin/sertifikasi yang relevan, serta **komisi dan afiliasi**.
- Pemasaran produk kripto hanya melalui media resmi pelaku usaha jasa keuangan.
- Penegakan: pembinaan, perintah tertulis, pemutusan akses media elektronik; satu sumber menyebut denda hingga Rp15 miliar untuk
  promosi produk keuangan ilegal.

Saya **belum** menemukan penjelasan apakah dan bagaimana aturan ini berlaku untuk **aplikasi** yang memuat edukasi, jadi
penerapannya ke Daily Rank adalah **[Verifikasi hukum]**.

### Apa artinya bagi fitur kita

| Fitur | Risiko | Pengaman yang sudah ada [Kode] | Tambahan yang disarankan |
|---|---|---|---|
| Jalur belajar dan kuis | Edukasi dianggap rekomendasi | Edukasi umum, tanpa nama produk | Tinjau konten dengan daftar periksa: tidak ada nama produk, tidak ada janji hasil |
| Profil risiko (5 tingkat) dan persona | Dianggap penilaian resmi atau saran | Disclaimer "edukatif, bukan rekomendasi produk atau asesmen resmi OJK" di layar hasil | Pertahankan di semua tempat profil muncul |
| Simulasi investasi virtual | Dianggap menjanjikan hasil | Uang virtual; peringatan volatilitas | Label "simulasi" dan tidak menampilkan hasil sebagai prediksi |
| Asisten AI (opsional) | Memberi rekomendasi produk | Hanya penjelasan; proposal harus dikonfirmasi; tidak menjanjikan hasil (REQ-AI-02) | Uji evaluasi dengan kasus penolakan (jaminan, produk spesifik) |
| Kemitraan dan kreator | Komisi tersembunyi | – | Ungkapan hubungan di semua materi (`04-go-to-market.md` §3) |
| Fitur dompet kripto dan pelacakan on-chain (`lib/feature/web3`) | Memperluas permukaan serangan dan permukaan regulasi (kripto disebut khusus di POJK 6/2026) | Di luar PRD | **Sembunyikan di balik modul opsional** sampai ada keputusan dan tinjauan hukum |

## 4. Toko aplikasi

Semua butir **[Verifikasi]**: kebijakan berubah, baca versi terbaru saat menyiapkan rilis.
- **Akses notifikasi** (fitur tangkap otomatis): izin sensitif; biasanya butuh deklarasi tujuan dan bukti bahwa fitur inti bergantung padanya.
  Risiko: ditolak atau diminta bukti; siapkan penjelasan, video demo, dan versi tanpa fitur itu.
- **Formulir keamanan data**: harus mencerminkan perilaku nyata (apa yang dikumpulkan, dibagikan, dienkripsi, dan bisa dihapus).
- **Langganan**: patuhi aturan penagihan, uji coba, pembatalan, dan pemulihan pembelian.
- **Aplikasi layanan keuangan**: periksa deklarasi untuk kategori keuangan; Daily Rank tidak memegang uang dan tidak memberi pinjaman.
- **Pembatasan usia** selaras §2.

## 5. Keamanan: model ancaman ringkas

| Ancaman | Kemungkinan | Dampak | Kontrol yang ada [Kode] | Kontrol yang kurang |
|---|---|---|---|---|
| Baca/tulis silang antar-pengguna (IDOR) | Sedang | **Sangat tinggi** | RLS di semua tabel; kepemilikan komposit `(id, user_id)`; uji dua-pengguna (I-19) | **Temuan nyata sudah ditemukan dan ditutup** (`seed_daily_financial_todos`); audit RLS tabel lama masih perlu (M12). Tiap fungsi `SECURITY DEFINER` baru wajib mengikuti D-17 |
| Pengambilalihan akun | Sedang | Tinggi | Supabase Auth, token di penyimpanan aman | Opsi MFA, kunci aplikasi biometrik (rencana PRD), notifikasi login baru |
| File impor berbahaya atau terlalu besar | Sedang | Sedang | Batas ukuran/tipe, tidak menebak format, dedup tanpa hapus diam-diam | Uji fuzz parser, pemindaian tipe file di server |
| OCR/AI menghasilkan kategori salah | Tinggi | Rendah-sedang | Antrean tinjauan; tidak ada penerimaan otomatis | Metrik koreksi per sumber |
| Prompt injection pada AI | Sedang | Sedang | AI hanya memberi proposal; perubahan butuh tap pengguna | Evaluasi dengan kasus serangan; filter masukan dari catatan/impor |
| Kebocoran kunci (service-role, AI) | Rendah-sedang | **Sangat tinggi** | Tidak ada kunci service-role di klien; kunci AI hanya lewat proxy | Pemindaian rahasia di CI, rotasi berkala, runbook §2.1 |
| Penyalahgunaan RPC (spam, scraping) | Sedang | Sedang | Kuota AI harian | Pembatasan laju pada RPC inti dan impor (`scale-and-reliability.md` O-4) |
| Kehilangan data | Rendah | Tinggi | Migrasi aditif dengan rollback teruji | Rencana cadangan/PITR dan latihan pemulihan (O-8) |
| Log yang membocorkan data | Sedang | Tinggi | Aturan: tanpa token, tanpa teks notifikasi mentah, tanpa nominal penuh di log server | Audit log klien dan server sebelum beta |

Tindakan keamanan sebelum beta terbuka: (1) uji penetrasi oleh pihak ketiga, (2) audit dependensi dan pemindaian rahasia di CI,
(3) pengujian RLS untuk **setiap** tabel baru, (4) latihan runbook insiden.

## 6. Daftar risiko

Skala: Kemungkinan dan Dampak = Rendah / Sedang / Tinggi (penilaian saya, **[Asumsi]**).

| ID | Risiko | K | D | Mitigasi | Status |
|---|---|---|---|---|---|
| R-01 | Total salah karena hitung ganda (transfer, refund, utang) | S | T | Model data normatif, invarian yang dites, hitung di server | Tes ada; backfill M3 belum |
| R-02 | Backfill merusak riwayat pengguna | S | T | Kolom aditif, dry run, laporan, tanpa langkah destruktif sebelum persetujuan | Rencana ada |
| R-03 | Pengguna berhenti karena setup berat | T | S | Setup bisa dilewati; transaksi pertama < 60 detik | Perlu diukur di beta |
| R-04 | Pelanggaran UU PDP (insiden data, persetujuan, retensi) | S | T | §2; runbook 3×24 jam; penjadwal retensi; DPIA | Banyak celah di §2 |
| R-05 | Konten dianggap rekomendasi tanpa izin (POJK 6/2026) | S | T | §3; tinjauan konten dan hukum | Tinjauan hukum belum |
| R-06 | Akses notifikasi ditolak toko | S | S | Versi tanpa fitur; dokumentasi tujuan | Belum disiapkan |
| R-07 | Biaya infrastruktur/AI melonjak | S | S | Perbaikan F-1, kuota AI, pemantauan biaya per MAU | F-1 sebagian |
| R-08 | Satu orang dan satu vendor (Supabase) sebagai titik tunggal | T | S | Dokumentasi, CI, ekspor data, migrasi dapat dipindah (Postgres standar) | Sebagian |
| R-09 | Retensi buruk meski produk benar | S | T | Beta tertutup untuk belajar; metrik funnel; tinjauan mingguan | Perlu data |
| R-10 | Daya bayar rendah | S | S | Inti gratis; uji harga; model alternatif (B2B2C) | Perlu data |
| R-11 | Permukaan fitur terlalu luas (RPG, web3, trading, bisnis) mengurangi fokus dan menambah risiko | T | S | Modul opsional di balik toggle; sembunyikan web3 sampai diputuskan | Keputusan K-5 |
| R-12 | Peringkat mendorong perilaku buruk (mencatat palsu demi XP, tekanan sosial) | S | S | XP hanya perilaku sehat, server-side sekali per kejadian, peringkat opt-in dan anonim | Uji H6 |

## 7. Daftar periksa sebelum beta terbuka

| # | Item | Pemilik | Status |
|---|---|---|---|
| 1 | Tinjauan hukum UU PDP: kategori data, DPO, hak subjek, lintas negara, usia (K-4) | Pemilik produk + penasihat | Belum |
| 2 | Tinjauan hukum POJK 6/2026 untuk konten belajar, profil risiko, simulasi, AI | idem | Belum |
| 3 | Kebijakan privasi dan syarat layanan, selaras fitur nyata | idem | Belum |
| 4 | DPIA singkat untuk pemrosesan data keuangan | Pemilik teknis | Belum |
| 5 | Catatan kegiatan pemrosesan (RoPA) | Pemilik teknis | Belum |
| 6 | Runbook insiden dan latihan | Pemilik teknis | Rancangan §2.1 |
| 7 | Penjadwal retensi (30 hari file, 7 hari kunci, 24 jam tautan) | Pemilik teknis | Fungsi ada, penjadwal belum |
| 8 | Ekspor dan hapus akun diverifikasi di perangkat | Pemilik teknis | Belum |
| 9 | Audit RLS semua tabel lama + uji dua-pengguna | Pemilik teknis | Sebagian (migrasi baru menutup satu celah) |
| 10 | Uji penetrasi pihak ketiga | Pemilik produk | Belum |
| 11 | Deklarasi toko (akses notifikasi, keamanan data) | Pemilik produk | Belum |
| 12 | Keputusan nasib fitur web3 (sembunyikan atau tinjau) | Pemilik produk | Belum |
