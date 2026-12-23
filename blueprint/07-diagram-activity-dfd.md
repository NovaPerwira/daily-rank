# 07 · Diagram Activity dan DFD — Daily Rank

Status: **DRAFT v0.1 (2026-11-01)**. Gambarnya ada di file `ux/design-v2/Daily-Rank.figcraft`, halaman **Diagram UML**.

Permintaan awalnya berbunyi "diagram activity dan n1 sampai seterusnya". Saya menafsirkan "n1" sebagai **level 1** dari **DFD (Data Flow
Diagram)**, jadi isinya: Activity diagram, lalu DFD Level 0, Level 1, dan Level 2 "dan seterusnya". Jika yang dimaksud berbeda, lihat §4.

Diagram ini **mendeskripsikan perilaku yang dirancang** berdasarkan kode (`lib/`, `supabase/`) dan dokumen (`PRD`, `financial-data-model`, `API_CONTRACT`,
`docs/auth-web3-tracking.md`). Bagian yang baru berupa desain v2 ditandai di `06-peta-fitur-dan-alur.md` §1; diagram tidak membedakannya.

---

## 1. Cara membaca

### Activity diagram (UML)
| Simbol | Arti |
|---|---|
| Lingkaran hitam | Awal alur |
| Lingkaran ganda | Akhir alur |
| Kotak membulat | Aksi atau langkah |
| Belah ketupat kuning | Keputusan; cabangnya diberi label (Ya, Tidak, dan seterusnya) |
| Jalur berwarna (swimlane) | Siapa yang melakukan: Pengguna, Aplikasi (di perangkat), Server (Supabase atau Edge Function) |
| Panah | Urutan. Garis yang naik atau memutar kembali adalah pengulangan |
| Catatan merah kecil di bawah titik akhir | Hasil dari cabang "Tidak" |

### DFD (gaya Yourdon–DeMarco)
| Simbol | Arti |
|---|---|
| Kotak oranye | Entitas luar: pihak di luar sistem (pengguna, bank, layanan blockchain, penyedia AI, toko aplikasi) |
| Kotak ungu membulat bernomor | Proses (mengubah data) |
| Kotak hijau berkode D | Penyimpanan data |
| Panah berlabel | Aliran data (apa yang dikirim), bukan urutan waktu |
| Panah dua arah | Data dibaca dan ditulis |

Aturan yang dijaga: setiap proses punya masukan dan keluaran; entitas luar tidak langsung membaca penyimpanan data; Level 1 memecah Level 0 dan
Level 2 memecah satu proses Level 1 tanpa mengubah aliran masuk-keluarnya.

## 2. Activity diagram (8)

| # | Diagram | Menjawab | Sumber |
|---|---|---|---|
| A1 | Registrasi dan setup awal | Dari assessment ke akun dan setup 4 langkah (semuanya boleh dilewati) | `docs/app-flow-v2.md`, `ux` S-01…S-03 |
| A2 | Catat transaksi cepat | Validasi klien, kunci idempoten, satu transaksi DB, hasil sama bila dikirim ulang | `API_CONTRACT` §3, REQ-TXN-01 |
| A3 | **Pencatatan otomatis dari notifikasi (bisa dinonaktifkan)** | Saklar, izin OS, kategori sumber, ekstrak, format, duplikat, mode, antrean | `autocapture/*`, D-05 |
| A4 | Impor file dengan pelacakan ke buku besar | Deteksi format, pratinjau, hash baris, batch, urungkan | `importer/*`, REQ-CAP-01…04 |
| A5 | Wallet Web3: pelacakan on-chain | SIWE, sinkron, harga IDR, klasifikasi, ingest atomik, jeda | `docs/auth-web3-tracking.md` |
| A6 | Tinjauan antrean | Periksa, ubah, terima atau tolak; tidak ada penerimaan karena waktu habis | `ux` S-18, REQ-CAP-02 |
| A7 | XP, rank, streak | XP sekali per kejadian; hanya kebiasaan sehat | REQ-GAM-01 |
| A8 | Asisten AI | Modul aktif, kuota, data cukup, konteks minimal, usulan Terapkan atau Tolak | REQ-AI-01, REQ-AI-02 |

## 3. DFD (4)

| Diagram | Isi |
|---|---|
| **Level 0** · konteks | Satu proses "Daily Rank" dan enam entitas luar: Pengguna, Bank dan e-wallet, Layanan blockchain dan harga, Penyedia identitas, Penyedia AI, Toko aplikasi |
| **Level 1** | Delapan proses: 1.0 Autentikasi dan profil · 2.0 Pencatatan manual · 3.0 Penangkapan otomatis · 4.0 Tinjauan dan buku besar · 5.0 Perhitungan dan pelaporan · 6.0 Gamifikasi · 7.0 Asisten AI · 8.0 Langganan Premium. Delapan penyimpanan: D1 Profil · D2 Rekening · D3 Transaksi · D4 Antrean dan batch impor · D5 XP · D6 Wallet dan on-chain · D7 Audit dan kunci idempoten · D8 Langganan |
| **Level 2 · proses 3.0** | 3.1 Baca notifikasi · 3.2 Urai file impor · 3.3 Sinkronkan wallet Web3 · 3.4 Normalisasi · 3.5 Deteksi duplikat dan terapkan mode. Saklar sumber di 3.1 dan 3.3 |
| **Level 2 · proses 4.0** | 4.1 Validasi dan cek kunci idempoten · 4.2 Antrean tinjauan · 4.3 Tulis transaksi dan transfer · 4.4 Refund, batalkan, urungkan, koreksi · 4.5 Catat audit |

Level 2 baru dibuat untuk dua proses yang paling berisiko terhadap kebenaran angka (3.0 dan 4.0). Proses lain (misalnya 5.0 Perhitungan, yang
memakai fungsi server seperti `monthly_cashflow`) bisa dipecah dengan cara yang sama bila diperlukan.

## 4. Yang belum dibuat

Jika "n1 sampai seterusnya" yang Anda maksud ternyata jenis diagram lain, ini daftar yang masih bisa ditambahkan:

| Diagram | Kegunaan |
|---|---|
| Use Case | Siapa (aktor) melakukan apa; batas sistem |
| Sequence | Urutan pesan antar komponen untuk satu skenario (misalnya sinkron Web3, atau sign-in wallet) |
| ERD | Tabel dan relasi (`transactions`, `accounts`, `income_sources`, `import_jobs`, …) dari `database/schema.md` |
| Class / komponen Flutter | Struktur kode (store, repository, API) |
| State diagram | Status objek (transaksi: posted ke voided; antrean: ragu ke diterima; langganan) |
| Deployment | Aplikasi, Supabase, Edge Function, layanan luar, dan penjadwal |

## 5. Catatan konsistensi

- A3 dan DFD 3.0 sama-sama menyatakan bahwa **teks notifikasi mentah dibuang** dan **sumber yang dimatikan tidak diproses**. Keduanya harus punya tes saat diimplementasikan
  (`06-peta-fitur-dan-alur.md` §3).
- A5 dan DFD 3.3 menunjukkan batasan yang masih berlaku: pelacakan Web3 hanya untuk akun yang masuk dengan wallet.
- Semua penulisan ke buku besar melewati proses 4.0 (A2, A4, A5, A6 berujung di sana). Itulah yang menjamin satu jalur tulis yang idempoten (D-13).
