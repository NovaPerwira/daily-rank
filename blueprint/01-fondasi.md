# 01 · Fondasi produk — Daily Rank

Status: **DRAFT v0.1 (2026-11-01)**. Dokumen strategi. Persyaratan terperinci tetap di `product/PRD.md`; definisi keuangan di
`architecture/financial-data-model.md`. Jika ada beda, kedua dokumen itu yang menang.

Label bukti: **[Sumber]** = punya sumber di `README.md` · **[Kode]** = terbaca di repo · **[Asumsi]** = pilihan saya, belum diuji ·
**[Hipotesis]** = perlu divalidasi dengan pengguna sungguhan.

---

## 1. Satu kalimat

> **Daily Rank membantu orang Indonesia memahami uangnya, mencatat tanpa ribet, dan membangun kebiasaan finansial yang sehat,
> dengan angka yang jujur dan peringkat yang menghargai konsistensi, bukan besarnya uang.**

Posisi dalam satu baris: *pencatat keuangan pribadi yang jujur secara hitungan dan menyenangkan secara kebiasaan.*

## 2. Masalah yang dipecahkan

| Masalah | Bukti | Label |
|---|---|---|
| Literasi keuangan belum merata: indeks nasional 66,46% (2025), literasi pasar modal hanya 17,78% dan fintech lending 24,90% | SNLIK OJK-BPS 2025 | [Sumber] |
| Akses sudah tinggi tapi pemahaman tertinggal: inklusi 80,51% vs literasi 66,46% | SNLIK 2025 | [Sumber] |
| Orang memiliki rekening dan e-wallet, tetapi tidak punya gambaran utuh: berapa kekayaan bersih, berapa yang benar-benar ditabung | Observasi produk, belum ada riset sendiri | [Hipotesis] |
| Aplikasi pencatat sering berhenti dipakai setelah minggu pertama karena pencatatan manual membosankan | Umum di kategori ini, belum diukur untuk Daily Rank | [Hipotesis] |
| Hitungan keuangan di banyak aplikasi menyesatkan (transfer dihitung pengeluaran, utang dan investasi bercampur) | Konflik C-01…C-12 yang ditemukan di kode sendiri | [Kode] |

Yang **belum kita ketahui** dan harus diriset sebelum klaim publik: seberapa besar orang mau membayar, dan apa penyebab
mereka berhenti mencatat. Lihat `02-target-market.md` §7.

## 3. Visi, misi, nilai

- **Visi:** setiap orang yang mencatat uangnya tahu posisinya hari ini dan langkah kecil berikutnya.
- **Misi:** membuat mencatat uang semudah dua ketukan, membuat angkanya bisa dipercaya, dan membuat konsistensi terasa dihargai.
- **Nilai yang tidak ditawar** (semuanya sudah menjadi aturan di PRD):
  1. **Jujur.** Fakta ("Tercatat") dan perkiraan ("Perkiraan") tampil berbeda. Tidak ada janji tanggal bebas finansial.
  2. **Tidak mengarang.** Data yang belum diisi tampil "Belum diisi", bukan nol. Impor yang tidak dikenali ditolak, bukan ditebak.
  3. **Privat.** Pencatatan di perangkat tetap lokal; cloud opsional (D-02). Teks notifikasi mentah tidak pernah disimpan.
  4. **Sehat.** XP hanya untuk mencatat, meninjau, menabung, belajar. Tidak untuk besar uang, untung trading, atau keberanian risiko. Tidak ada pay-to-win.
  5. **Bisa dikoreksi.** Semua hasil impor atau AI bisa diubah pengguna; AI tidak mengubah catatan tanpa konfirmasi.

## 4. Pilar produk

| Pilar | Janji ke pengguna | Fitur inti (PRD) | Modul |
|---|---|---|---|
| **Catat** | "Dua ketukan dari mana saja" | Catat cepat, transfer, impor CSV/PDF, scan struk, tangkap notifikasi (Android) | accounts, transactions, capture |
| **Pahami** | "Aku tahu posisiku hari ini" | Beranda, kekayaan bersih, ringkasan bulan, tinjauan mingguan | networth, dashboard |
| **Rencanakan** | "Aku tahu langkah berikutnya" | Anggaran, tujuan dengan alokasi, utang, kebebasan finansial (rentang skenario) | planning, freedom |
| **Konsisten** | "Kebiasaan baikku terlihat" | XP, rank, streak, quest harian, pencapaian | gamification |
| **Belajar** | "Aku makin paham" | Jalur belajar sesuai profil, kuis, simulasi virtual | learning |

Modul opsional yang **tidak** dijual di awal: bisnis/freelance, trading, investasi/aset, asisten AI. Muncul bertahap lewat
Fitur lanjutan (REQ-ONB-02).

## 5. Yang bukan Daily Rank (non-goals)

- Bukan bank, bukan pemberi pinjaman, tidak memegang uang pengguna.
- Bukan perekomendasi produk investasi. Edukasi umum boleh; rekomendasi produk pasar modal butuh izin (lihat `05-risiko-kepatuhan.md` §3).
- Bukan platform trading atau eksekusi order.
- Bukan sistem akuntansi penuh (tanpa pajak, payroll, inventori, double-entry; PRD §6).
- Bukan permainan judi: tidak ada hadiah acak di jalur inti, gacha hanya kosmetik (P2).

## 6. Keunggulan yang dimiliki, dinilai jujur

| Keunggulan | Seberapa sulit ditiru | Catatan |
|---|---|---|
| Mesin hitung jujur (transfer ≠ pengeluaran, refund ≠ pemasukan, utang = rekening) dengan invarian yang dites | **Sedang-tinggi** | Butuh disiplin dan tes, bukan fitur yang terlihat. 113 tes SQL sudah menjaganya [Kode] |
| Pencatatan lokal dari notifikasi, tanpa menyimpan teks mentah | **Sedang** | Hanya Android; butuh sampel format sumber yang diverifikasi. Registry produksi masih kosong [Kode] |
| Gamifikasi yang hanya menghargai perilaku sehat | **Rendah** | Mudah ditiru; nilainya ada di eksekusi dan nada, bukan ide |
| Konteks Indonesia (e-wallet, bank lokal, bahasa, rupiah) | **Sedang** | Keunggulan hanya jika adaptor format benar-benar diverifikasi |
| Kepercayaan dan privasi | **Tinggi, tapi lambat dibangun** | Satu insiden data menghapusnya. Lihat `05-risiko-kepatuhan.md` |

Kesimpulan: **tidak ada satu fitur yang menjadi parit.** Parit-nya adalah *angka yang bisa dipercaya* ditambah *kebiasaan yang
bertahan*. Keduanya baru terbukti setelah ada pengguna, jadi kecepatan belajar dari pengguna lebih penting daripada
menambah fitur.

## 7. Metrik utama (North Star)

**Weekly Active Recorders (WAR)**: pengguna yang mencatat ≥ 3 transaksi terkonfirmasi dalam 7 hari. Selaras PRD §7.

| Tahap funnel | Metrik | Target |
|---|---|---|
| Aktivasi | Waktu ke transaksi pertama; persentase yang mencatat dalam 60 detik pertama setelah setup | **Akan di-baseline**, bukan dijanjikan |
| Kebiasaan | Pengguna dengan ≥ 3 transaksi di minggu pertama | di-baseline |
| Nilai | Penyelesaian tinjauan mingguan | di-baseline |
| Retensi | D7, D30, D90 | di-baseline |
| Kualitas data | Persentase catatan impor yang dikoreksi pengguna; selisih rekonsiliasi per 1.000 pengguna (target 0) | PRD §7 |

**Bukan** KPI: jumlah transaksi, frekuensi belanja, risiko yang diambil, nominal uang. Menjadikannya KPI mendorong perilaku
yang justru ingin dicegah.

Pagar pengaman (guardrail): tidak ada selisih rekonsiliasi di staging; tidak ada baca silang antar-pengguna; laju error
money-write di bawah 0,5% (lihat `architecture/scale-and-reliability.md` §4).

## 8. Identitas

- **Nama:** Daily Rank (D-03). Nama paket `life_rank`, application id `com.kavushion.liferank`, dan skema `kavushion://` **tidak
  diubah** (D-14); hanya nama yang terlihat pengguna yang diselaraskan menjadi "Daily Rank".
- **Bahasa:** Indonesia dulu; semua teks lewat kunci agar Inggris bisa ditambah (UX §Language).
- **Nada:** hangat, ringkas, tidak menggurui, tidak menakut-nakuti. Nada pengingat mengikuti persona (Guardian lembut, Strategist
  ringkas, Explorer penasaran, Challenger kompetitif).
- **Visual:** ungu-biru `#3629B7` sebagai primer, Poppins, kartu bersih; mode terang dan gelap (`lib/core/theme/app_colors.dart`).
  Usulan desain ulang ada di `ux/design-v2/` (belum menjadi keputusan; lihat `README.md`).

## 9. Fondasi teknis dalam satu halaman

| Lapisan | Pilihan | Alasan | Dokumen |
|---|---|---|---|
| Aplikasi | Flutter, satu basis kode (Android dulu, lalu iOS, web, desktop) | D-01 | `architecture/architecture.md` |
| Backend | Supabase: Auth, Postgres dengan RLS, RPC, Edge Functions | D-06, D-13 | `API/API_CONTRACT.md` |
| Kebenaran angka | Dihitung di server dengan vektor tes yang sama | D-10 | `architecture/financial-data-model.md` |
| Privasi | Lokal dulu, cloud opsional; tanpa teks notifikasi mentah | D-02, D-05 | `05-risiko-kepatuhan.md` |
| Skala | Total lewat RPC, daftar berpaginasi, tanpa push ke tabel bersama | D-15…D-17 | `architecture/scale-and-reliability.md` |

## 10. Keputusan terbuka untuk pemilik produk

| # | Keputusan | Pengaruh | Rekomendasi saya |
|---|---|---|---|
| K-1 | Arah visual: lanjut template Finology (kerja yang sedang berjalan di working tree) atau desain baru di `ux/design-v2/` | Semua layar utama | Pilih satu sebelum mengerjakan layar berikutnya; jangan campur |
| K-2 | Segmen pembuka (beachhead): karyawan muda urban 22-35 | Pesan, kanal, onboarding | Setuju, lalu validasi dengan 20 wawancara (`02-target-market.md` §7) |
| K-3 | Harga Premium | Model bisnis | Uji dengan survei harga sebelum menetapkan (`03-model-bisnis.md` §3) |
| K-4 | Tinjauan hukum (UU PDP, POJK 6/2026, kebijakan Play) | Syarat rilis publik | Lakukan sebelum beta terbuka (D-05 masih default) |
| K-5 | Apakah Life RPG Pack (karier, kebiasaan, kesehatan) tetap ada | Fokus produk | Tahan; fokus keuangan dulu, sesuai `docs/app-flow-v2.md` §10 |
