# 06 · Peta fitur dan alur logika — Daily Rank

Status: **DRAFT v0.1 (2026-11-01)**. Diagram ditulis dengan Mermaid (tampil otomatis di GitHub dan VS Code). Versi gambar ada di halaman
**Diagram** pada file tunggal `ux/design-v2/Daily-Rank.figcraft`.

Label status setiap fitur: **Ada** = kode ada di repo · **Sebagian** = ada sebagian, lihat catatan · **Desain** = baru berupa desain v2,
belum diimplementasikan · **Rencana** = ada di PRD/roadmap, belum ada kode atau desain.

---

## 1. Fitur apa saja, dan mana yang bisa dimatikan

Prinsip: **fitur otomatis dan pembawa data eksternal selalu punya saklar**. Mematikan saklar menghentikan fitur itu, **tidak menghapus
data yang sudah tercatat**, dan pencatatan manual tetap tersedia.

| # | Fitur | Status | Bisa dimatikan? | Bawaan | Dimatikan di mana |
|---|---|---|---|---|---|
| 1 | **Pencatatan otomatis dari notifikasi** (bank, e-wallet, belanja) | Ada (Android; diuji JVM, belum di perangkat; registry produksi kosong) | **Ya** | Mati sampai pengguna menyetujui akses notifikasi | Profil → Sumber otomatis → Notifikasi |
| 2 | Mode tangkapan: Otomatis, Hybrid, Selalu tanya | Ada di kode (`CaptureMode`) | Memilih mode | Hybrid (usulan) | Pencatatan otomatis |
| 3 | Sumber yang dibaca: Bank, E-wallet, Belanja | Ada di kode (`CaptureSourceCategory`) | **Ya**, per kategori | Atur pengguna | Pencatatan otomatis |
| 4 | **Impor file** (CSV, XLSX, PDF teks, tempel), urungkan per batch | Ada | Tidak berjalan sendiri; hanya saat pengguna mengimpor | – | Riwayat impor |
| 5 | **Wallet Web3**: lacak masuk, keluar, swap, gas di 6 jaringan | Ada, **hanya untuk akun yang masuk dengan wallet** | **Ya**, bisa dijeda | Aktif setelah wallet terverifikasi | Wallet Web3 |
| 6 | Scan struk (OCR di perangkat; AI hanya opsional) | Ada | Hanya saat dipakai | – | – |
| 7 | Catat lewat teks ("makan siang 25rb") | Ada (`QuickTransactionParser`) | Hanya saat dipakai | – | – |
| 8 | Sinkron cloud | Ada | **Ya** | **Mati** | Profil → Sinkron cloud |
| 9 | Antrean tinjauan (semua sumber otomatis mendarat di sini) | Ada (unifikasi: Sebagian) | Tidak (inti) | – | – |
| 10 | Misi, streak, XP, rank, pencapaian | Ada | Disarankan **mode tenang** (menyembunyikan gamifikasi) | Aktif | **Desain/usulan** |
| 11 | Boss tagihan | Sebagian (data contoh, bill nyata direncanakan P1) | Ya (usulan) | Aktif | Usulan |
| 12 | Papan peringkat | Ada | **Ya**, opt-in dan anonim | Anonim | Privasi |
| 13 | Asisten AI (chat, usulan Terapkan/Tolak) | Sebagian: `ai-proxy` dengan kuota ada, asisten bertool dan sitasi belum | **Ya**, modul Fitur lanjutan | **Mati** | Fitur lanjutan |
| 14 | Modul Bisnis, Trading, Investasi/aset | Rencana | **Ya**, tersembunyi sampai dinyalakan | **Mati** | Fitur lanjutan |
| 15 | Pengingat (nada mengikuti persona) | Ada | **Ya** | Atur pengguna | Pengaturan |
| 16 | Hasil profil risiko dan persona | Ada | Bisa dinilai ulang | – | Karakterku |

Catatan: "Mode tenang" (butir 10) belum ada di spesifikasi; saya usulkan agar gamifikasi yang diperluas di desain v2 tidak memaksa pengguna yang
tidak menyukainya.

## 2. Peta fitur

```mermaid
flowchart LR
  subgraph MASUK["Masuk dan akun"]
    A1[Welcome + assessment] --> A2[Daftar / masuk<br/>email, Google, wallet] --> A3[Setup 4 langkah<br/>bisa dilewati]
  end
  subgraph CATAT["Pencatatan"]
    C1[Catat cepat + transfer]
    C2[Catat lewat teks]
    C3[Scan struk]
    C4["Notifikasi otomatis<br/>(bisa dimatikan)"]
    C5[Impor file]
    C6["Wallet Web3<br/>(bisa dijeda)"]
    C7[Antrean tinjauan]
  end
  subgraph PAHAM["Pahami"]
    P1[Beranda + ringkasan bulan]
    P2[Rekening + rekonsiliasi]
    P3[Kekayaan bersih]
    P4[Tinjauan mingguan]
  end
  subgraph RENCANA["Rencanakan"]
    R1[Anggaran] --- R2[Tujuan + alokasi] --- R3[Utang] --- R4["Kebebasan finansial<br/>(Perkiraan)"]
  end
  subgraph HABIT["Kebiasaan"]
    H1[Misi + streak] --- H2[XP + rank] --- H3[Pencapaian] --- H4[Boss tagihan] --- H5["Papan peringkat<br/>(opt-in)"]
  end
  subgraph AI["AI dan lanjutan"]
    I1["Asisten AI<br/>(Fitur lanjutan)"] --- I2["Bisnis, Trading, Investasi<br/>(opsional)"]
  end
  A3 --> CATAT
  C1 --> C7
  C2 --> C7
  C3 --> C7
  C4 --> C7
  C5 --> C7
  C6 --> C7
  C7 --> P1
  P1 --> P2
  P1 --> P3
  P1 --> P4
  P4 --> RENCANA
  P1 -.XP sekali per kejadian.-> HABIT
  P1 -.minta saran.-> I1
```

## 3. Contoh utama: pencatatan otomatis dari notifikasi, bisa dinonaktifkan

```mermaid
flowchart TD
  N0([Notifikasi masuk dari aplikasi bank atau e-wallet]) --> N1{"Saklar<br/>Tangkap dari notifikasi<br/>aktif?"}
  N1 -- Tidak --> OFF["Dilewati sepenuhnya:<br/>tidak ada yang dibaca, diproses, atau dicatat.<br/>Data lama tetap. Catat manual tetap bisa."]
  N1 -- Ya --> N2{"Akses notifikasi<br/>diizinkan OS?"}
  N2 -- Tidak --> N2a["Tampilkan cara mengizinkan.<br/>Fitur tidak berjalan."]
  N2 -- Ya --> N3{"Kategori sumber<br/>dinyalakan?<br/>Bank / E-wallet / Belanja"}
  N3 -- Tidak --> OFF2[Notifikasi diabaikan]
  N3 -- Ya --> N4["Ekstrak jumlah, tanggal, jenis.<br/>Teks mentah dibuang, tidak disimpan atau diunggah."]
  N4 --> N5{"Format dikenali<br/>dan terverifikasi?"}
  N5 -- Tidak --> N5a["Tidak ditebak.<br/>Masuk antrean dengan alasan, atau diabaikan."]
  N5 -- Ya --> N6{"Duplikat?<br/>(hash + sumber)"}
  N6 -- Ya --> N6a["Ditandai Mungkin duplikat<br/>untuk ditinjau, tidak dihapus diam-diam"]
  N6 -- Tidak --> N7{Mode tangkapan}
  N7 -- Otomatis --> REC[(Tercatat)]
  N7 -- "Hybrid, keyakinan tinggi" --> REC
  N7 -- "Hybrid, ragu" --> Q[Antrean tinjauan]
  N7 -- Selalu tanya --> Q
  N6a --> Q
  N5a --> Q
  Q --> U{Pengguna}
  U -- Terima / ubah lalu terima --> REC
  U -- Ini transfer --> T["Pasangkan dengan sisi lawan:<br/>bukan pemasukan atau pengeluaran"]
  U -- Tolak --> X["Tidak dicatat.<br/>Hash diingat agar tidak muncul lagi"]
  T --> REC
  REC --> L["Buku besar → server menghitung saldo,<br/>ringkasan bulan, kekayaan bersih"]
```

**Perilaku saklar yang dijamin** (harus punya tes saat diimplementasikan):
1. Saklar mati ⇒ nol notifikasi diproses, nol transaksi baru dari sumber itu.
2. Mematikan tidak menghapus transaksi yang sudah ada. Penghapusan data tangkapan lokal adalah tindakan terpisah dan menanyakan konfirmasi.
3. Menyalakan lagi tidak mengimpor ulang notifikasi lama; hanya yang datang sesudahnya.
4. Teks mentah notifikasi tidak pernah masuk log, penyimpanan, atau jaringan (D-05).

## 4. Impor file, dengan pelacakan langsung ke buku besar

```mermaid
flowchart TD
  I0([Pengguna memilih impor]) --> I1["Pilih sumber atau tempel teks"]
  I1 --> I2{"Format dikenali<br/>dan didukung?"}
  I2 -- Tidak --> I2a["Pesan: Format belum didukung.<br/>Tidak ada tebakan"]
  I2 -- Ya --> I3["Pratinjau:<br/>jumlah baru, perlu ditinjau, error + nomor baris"]
  I3 --> I4["Pertanyaan: urutan tanggal,<br/>tujuan transfer"]
  I4 --> I5{"Hash baris<br/>sudah ada?"}
  I5 -- Ya --> I5a["0 baru, N sudah ada<br/>(impor ulang aman)"]
  I5 -- Tidak --> I6[Konfirmasi]
  I6 --> Q[Antrean tinjauan untuk baris ragu]
  I6 --> REC[(Tercatat, terhubung ke batch impor)]
  Q --> REC
  REC --> I7["Ringkasan batch<br/>+ Urungkan impor"]
  I7 -- Urungkan --> VOID["Seluruh transaksi batch dibatalkan,<br/>riwayat tetap tersimpan"]
  I3 -. koreksi kategori sekali .-> RULE["Aturan merchant diingat<br/>(bisa dimatikan)"]
```

## 5. Wallet Web3: pelacakan on-chain otomatis, bisa dijeda

```mermaid
flowchart TD
  W0([Masuk dengan wallet]) --> W1["Tanda tangan pesan SIWE<br/>(gratis, tanpa gas)"]
  W1 --> W2["Supabase memverifikasi tanda tangan<br/>→ alamat terverifikasi"]
  W2 --> W3{"Lacak otomatis<br/>aktif?"}
  W3 -- "Tidak (dijeda)" --> W3a["Server dan cron melewati wallet ini.<br/>Transaksi lama tetap"]
  W3 -- Ya --> W4["Saat app aktif (maks. tiap 5 menit)<br/>atau cron tiap 15 menit"]
  W4 --> W5["Edge Function web3-sync:<br/>6 jaringan, mulai 30 hari terakhir, lalu per blok"]
  W5 --> W6{"Harga Rupiah<br/>tersedia?"}
  W6 -- Tidak --> W6a["Jaringan itu tidak dimajukan,<br/>dicoba lagi nanti. Tidak ada nominal tebakan"]
  W6 -- Ya --> W7{Jenis on-chain}
  W7 -- Terima --> K1[Kripto Masuk]
  W7 -- Kirim --> K2[Kripto Keluar]
  W7 -- "Keluar + masuk di tx yang sama" --> K3[Swap Kripto: selisih bersih]
  W7 -- "Pengirim membayar gas" --> K4[Biaya Gas]
  K1 --> LED[(Buku besar, dompet Web3 Wallet)]
  K2 --> LED
  K3 --> LED
  K4 --> LED
  LED --> DEL{"Pengguna menghapus<br/>transaksi?"}
  DEL -- Ya --> DEL1["Tidak dibuat ulang<br/>(hash tetap tercatat)"]
```

**Batasan yang jujur** (dari `docs/auth-web3-tracking.md`): pelacakan hanya untuk akun yang login dengan wallet; menautkan wallet ke akun
email atau Google belum ada. Hanya koin native dan stablecoin (dikenali dari alamat kontrak) yang dicatat. Token lain dan NFT tidak dicatat
karena nilainya tidak bisa dihargai andal. Biaya data L1 di L2 tidak dihitung. Paket gratis Etherscan V2 mungkin tidak mencakup semua jaringan.

## 6. Dari catatan ke angka dan kebiasaan

```mermaid
flowchart LR
  LED[(Buku besar)] --> S1["Server: saldo rekening,<br/>ringkasan bulan (monthly_cashflow),<br/>kekayaan bersih"]
  S1 --> B1[Beranda dan Tercatat]
  S1 --> B2["Tinjauan mingguan"]
  S1 --> B3["Kebebasan finansial<br/>(Perkiraan + asumsi)"]
  LED --> X1{"Kejadian sehat?<br/>catat, tinjau, menabung, belajar"}
  X1 -- Ya --> X2["XP dari server,<br/>sekali per kejadian"]
  X1 -- "Tidak (besar uang, risiko, untung)" --> X3[Tidak ada XP]
  X2 --> G1[Rank, streak, misi, pencapaian]
  G1 --> G2["Toast XP kecil<br/>(tanpa layar perayaan saat mencatat uang)"]
  G1 --> G3{"Tampil di papan<br/>peringkat?"}
  G3 -- "Ya (opt-in)" --> G4[Anonim, tanpa nominal]
  G3 -- Tidak --> G5[Tidak tampil]
```

## 7. Asisten AI

```mermaid
flowchart TD
  Q0([Pengguna bertanya]) --> Q1{"Modul Asisten<br/>dinyalakan?"}
  Q1 -- Tidak --> Q1a[Ajak menyalakan di Fitur lanjutan]
  Q1 -- Ya --> Q2{"Kuota harian<br/>masih ada?"}
  Q2 -- Tidak --> Q2a["Tampilkan kapan jatah kembali (00:00 WIB)"]
  Q2 -- Ya --> Q3{"Data cukup?"}
  Q3 -- Tidak --> Q3a["Katakan data kurang,<br/>tawarkan isi perkiraan manual"]
  Q3 -- Ya --> Q4["Konteks minimal sesuai periode<br/>(angka dari server, bukan semua baris)"]
  Q4 --> Q5["Jawaban: dasar jawaban (periode, metrik),<br/>Tercatat vs Perkiraan"]
  Q5 --> Q6{"Ada usulan perubahan?"}
  Q6 -- Tidak --> END([Selesai])
  Q6 -- Ya --> Q7["Kartu usulan:<br/>Terapkan / Tolak"]
  Q7 -- Terapkan --> Q8[Lewat RPC biasa, satu langkah undo]
  Q7 -- Tolak --> END
```

Aturan tetap: AI tidak mengubah catatan tanpa konfirmasi, tidak menjanjikan hasil atau tanggal bebas finansial, dan tidak merekomendasikan produk
pasar modal (`05-risiko-kepatuhan.md` §3).

## 8. Alur pertama kali dan harian

```mermaid
flowchart TD
  F0([Buka app pertama kali]) --> F1[Welcome 3 slide] --> F2["Assessment 11 soal<br/>(bisa dilewati, resume 7 hari)"]
  F2 --> F3["Hasil: profil risiko + persona<br/>(edukatif)"] --> F4[Daftar atau masuk]
  F4 --> F5["Setup 4 langkah (semua bisa dilewati):<br/>karakter, dompet, misi utama, budget + pengingat"]
  F5 --> H0
  subgraph HARIAN["Loop harian"]
    H0[Beranda] --> H1["Catat dua ketukan<br/>atau tinjau yang otomatis"]
    H1 --> H2["Ringkasan + misi + streak"]
    H2 --> H3{Akhir minggu?}
    H3 -- Ya --> H4["Tinjauan mingguan 2 menit"]
    H3 -- Tidak --> H0
    H4 --> H0
  end
```

## 9. Apa yang belum terjawab

| # | Pertanyaan | Dampak | Keputusan |
|---|---|---|---|
| 1 | Menautkan wallet ke akun email/Google (saat ini hanya login wallet) | Pelacakan Web3 hanya untuk sebagian pengguna | Rencanakan atau tolak; web3 sebaiknya modul opsional (`05-risiko-kepatuhan.md` R-11) |
| 2 | "Mode tenang" untuk gamifikasi | Pengguna yang tidak suka gamifikasi | Usulan, perlu keputusan produk |
| 3 | "Hapus data tangkapan lokal" (tombol di layar H-02b) | **Belum ada di kode** (dicek 2026-11-01): hanya ada hapus salinan cloud (`purgeCloudCopy`) dan hapus lunak per transaksi (`CaptureRepository.delete`). Tombol ini fitur baru | Bangun sebagai fungsi terpisah dengan konfirmasi dan tes, atau hapus tombol dari desain |
| 4 | Aturan merchant diingat: apakah bisa dimatikan | Privasi dan kontrol | Usulan: ya, per REQ-TXN-05 (opt-out) |
| 5 | Jadwal sinkron Web3 saat app tertutup butuh `pg_cron` di proyek | Pelacakan sesuai janji "tiap 15 menit" | Aktifkan di staging dan verifikasi |
