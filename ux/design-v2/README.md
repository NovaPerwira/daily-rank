# Desain v2 (usulan) — satu file

Status: **USULAN. Belum diimplementasikan di Flutter.** Dibuat 2026-11-01 di FigCraft dari `ux/navigation-and-screens.md` (S-01…S-50)
dan `lib/core/theme/app_colors.dart` (palet terang dan gelap yang sama, font Poppins, ikon Lucide).

## Satu file: `Daily-Rank.figcraft`

Buka dengan [FigCraft](https://github.com/storytold/figcraft). Isinya lima halaman:

| Halaman | Isi |
|---|---|
| **Blueprint** | 12 dokumen: indeks, 01 Fondasi, 02 Target market, 03 Model bisnis, 04 Go-to-market, 05 Risiko dan kepatuhan, 06 Peta fitur dan alur, 07 Diagram Activity dan DFD, 08 Kritik dan rekomendasi fitur, 09 Blueprint v3 dan DFD, 10 Alasan masuk dan gamifikasi, Arsitektur skala. Sumber utamanya tetap file markdown di `blueprint/` dan `architecture/`; halaman ini adalah salinan baca |
| **Desain · Terang** | 86 layar (390 px lebar) per alur, mode terang; baris "I" adalah desain v3/v4 (Tutup Hari, gamifikasi yang terasa) dan baris "J" adalah Alasan masuk (R-01 sampai R-06) dan gamifikasi (Q-01 sampai Q-05) |
| **Desain · Gelap** | 86 layar yang sama, mode gelap |
| **Prototype** | Prototipe interaktif penuh: 78 layar x 2 tema (terang dan gelap), 2.220 interaksi, 261 variabel. Saklar on/off, segmen dan chip memilih, tombol dan kartu berpindah layar atau memunculkan toast, kolom isian membuka papan ketik, layar tinggi bisa di-scroll. Mode gelap lewat saklar di Profil. Buka halaman ini, tekan Play, pilih alur (Peta prototipe, Pengguna baru, dll.). Dibuat oleh `source/lr_proto2.py` |
| **Diagram** | Peta fitur (inti, bisa dimatikan, modul opsional) dan Alur logika data otomatis |
| **Diagram UML** | 8 Activity diagram dengan swimlane (registrasi, catat cepat, notifikasi otomatis yang bisa dinonaktifkan, impor, Web3, tinjauan antrean, XP, Asisten AI) dan DFD Level 0, Level 1, serta dua Level 2 (3.0 Penangkapan otomatis, 4.0 Buku besar) |

`source/` berisi skrip Python yang membangun file ini lewat control channel FigCraft (`python lr_single.py` saat FigCraft berjalan dengan
`--control 47800`). Hanya itu yang perlu dijalankan untuk membangun ulang seluruh file.

## Layar → spesifikasi

| Alur | Layar (ID spesifikasi) |
|---|---|
| Masuk | Welcome ×3 (S-01), Assessment dan Hasil profil (S-02), Login dan Daftar (S-03), Setup 1–4 (S-03) |
| Inti | Beranda (S-10) dengan gamifikasi dan saran Asisten, Beranda kosong, Transaksi (S-11), Catat cepat (S-12), Transfer (S-13), Detail transaksi (S-14), Rekening (S-16), Rekonsiliasi (S-17) |
| Tangkap | Antrean tinjauan (S-18), Impor (S-19), Pencatatan otomatis (S-20) |
| Perencanaan | Sumber penghasilan (S-30), Tujuan (S-31), Anggaran (S-32), Utang (S-33), Kebebasan finansial (S-34), Kekayaan bersih (S-35), Tinjauan mingguan (S-36) |
| Lain | Progres, Profil, Fitur lanjutan (S-50) |
| Gamifikasi (G-01…G-08) | Misi harian, Papan peringkat (opt-in, anonim), Pencapaian, Boss tagihan, Karakterku, Streak, Toast XP, Sheet naik rank |
| Asisten AI dan pencatatan cerdas (A-01…A-05) | Asisten (dasar jawaban, Tercatat/Perkiraan, usulan Terapkan/Tolak), kuota habis, data kurang, Scan struk, Hasil scan, Catat lewat teks |
| Sumber otomatis (H-01…H-06) | Hub Sumber otomatis (saklar per sumber), Notifikasi aktif dan **nonaktif**, Riwayat impor (urungkan per batch), Wallet Web3 terlacak dan belum terhubung, Transaksi berlabel sumber |

Belum digambar: S-15 Refund, S-60 Bisnis, S-70 Trading, S-80 Investasi (modul opsional atau lembar kecil).

## Aturan spesifikasi yang diterapkan

- Fakta berlabel **Tercatat**; perkiraan memakai garis putus-putus dan label **Perkiraan** (S-34).
- "Belum diisi", bukan nol, untuk saldo awal atau penghasilan yang belum diketahui.
- Transfer tampil sebagai satu baris netral dengan kalimat "Transfer tidak dihitung sebagai pemasukan atau pengeluaran" (S-13).
- Gamifikasi **sengaja melonggarkan** spesifikasi §3 (XP hanya di Progres) atas permintaan pemilik: Beranda menampilkan streak, XP mini, dan
  misi harian. Aturan inti tetap: tidak ada layar perayaan saat mencatat uang (XP hanya toast kecil), XP hanya dari kebiasaan sehat, peringkat
  opt-in dan anonim, boss memakai tagihan nyata tanpa hadiah acak.
- Asisten AI menyebut dasar jawabannya, memisahkan fakta dari perkiraan, dan usulan baru berlaku setelah **Terapkan** (REQ-AI-01, REQ-AI-02).
- Semua sumber otomatis punya saklar; mematikan tidak menghapus data yang sudah tercatat.
- Disclaimer edukatif pada hasil profil dan simulasi (`blueprint/05-risiko-kepatuhan.md` §3).
- Target sentuh ≥ 48 dp dan kontras mengikuti token tema; **belum diuji** pada perangkat.

## Perbedaan dari kerja Finology di working tree

| Hal | Finology | Desain v2 |
|---|---|---|
| Tab bawah | Beranda, Rekening, **+**, Anggaran, Transaksi | Beranda, Transaksi, **+**, Tujuan, Progres, Profil (spesifikasi §2.1) |
| Tombol tengah | Lingkaran merah | Lingkaran primer (`#3629B7`) |
| Palet | Sama | Sama |

Bottom bar v2 sudah diimplementasikan (branch `feature/ui-v2`); layar lainnya belum.

## Ikon

Desain memakai **Lucide** (lisensi ISC; pemberitahuan lisensi ada di `source/lucide_paths.py`). Untuk Flutter pakai `lucide_icons_flutter`
(nama ikon sama: `house`, `wallet`, `sparkles`, dan seterusnya). Jangan menyalin ikon dari produk lain.

## Keterbatasan

- Ilustrasi onboarding hanya komposisi bentuk sederhana, bukan aset akhir.
- Semua data adalah data demo fiktif (nama, nominal, alamat wallet).
- Teks belum diuji pada skala font 200%; panjang teks Indonesia nyata bisa berbeda.

## Penyempurnaan gaya Apple (2026-11-01)

Diterapkan dari skill `apple-design` pada kit (`source/lr.py`) dan prototipe (`source/lr_proto2.py`):

| Prinsip | Penerapan |
|---|---|
| Tipografi: tracking dan leading menurut ukuran | Teks besar dirapatkan (-2% sampai -2,5%) dengan leading rapat (112-125%); teks kecil sedikit dilonggarkan; paragraf 145% |
| Material dan kedalaman | Bilah bawah berbahan kaca (translusen + blur latar); konten di-scroll di bawahnya; tepi scroll berupa gradien di bawah status bar; bayangan kartu dua lapis |
| Area sentuh | Tombol ikon 44 px (sebelumnya 40) |
| Label spesifik | Tab pertama "Beranda" menjadi "Hari ini" (nama frame tetap "Nav Beranda") |
| Gerak: pegas | Pindah layar dan toast memakai pegas redaman 1,0 (response 0,4 s); sheet dan papan ketik redaman 0,8 (response 0,3 s) |
| Konsistensi spasial | Toast masuk dan keluar lewat atas; sheet dan papan ketik masuk dan keluar lewat bawah |
| Agency dan pengampunan | Aksi destruktif (hapus akun, hapus data tangkapan) lewat sheet konfirmasi; aksi yang bisa dibalik (terima, tolak, batalkan, refund) memunculkan toast dengan tombol Urungkan |

Catatan: Figma/FigCraft tidak punya gestur seret berkecepatan, proyeksi momentum, atau rubber-band; bagian itu dari skill tidak bisa diterapkan di prototipe ini dan baru relevan saat diimplementasikan di Flutter.

## Gamifikasi yang terasa dan alasan masuk (v4)

Menjawab masukan "gamifikasi kurang terasa dan alasan orang masuk kurang". Dokumen: `blueprint/10-alasan-masuk-dan-gamifikasi.md`.

- **Beranda (V3-03)** dan **Hari tertutup (V3-06)** dirancang ulang: cincin level, api streak, misi harian, Peti Harian dan Mingguan, liga, XP dengan rincian, perayaan.
- **Baru (Q):** Peti harian, Jalur Kebebasan, Liga mingguan, Naik level, Teman streak.
- **Baru (R, alasan masuk):** Kenapa Daily Rank, Tujuan, Rencana 90 hari, Lihat nilainya dulu, Komitmen, Cara kerjanya. Urutan onboarding: R-01, R-02, V3-01, V3-02, R-03, R-04, R-05.
- Prinsip tetap: XP hanya dari kebiasaan (bukan besar uang), isi peti terlihat dan pasti (tanpa hadiah acak), streak pemaaf, semua bisa dimatikan. Semua angka adalah contoh.

## Arsitektur navigasi v5 (2026-11-01)

Menjawab masukan "navbar dan halamannya kurang jelas". Detail dan alasannya: `blueprint/10-alasan-masuk-dan-gamifikasi.md` bagian 8; diagramnya di halaman **Diagram** ("Arsitektur navigasi v5").

- **Bilah bawah:** Hari ini · Catatan · [+ Catat] · Jalur · Capaian. Tab aktif ditandai ikon dalam pil dan label tebal; label 11 px dengan kontras lebih tinggi.
- **Profil** dibuka lewat avatar di kanan atas (bukan tab).
- **Header seragam** di halaman tab: judul besar, satu kalimat tujuan, dan sub-navigasi (Catatan: Transaksi / Perlu ditinjau / Rekening; Jalur: Peta / Tujuan / Anggaran / Utang / Kekayaan).
- **Hub Capaian (Q-00)** baru: level, Peti, Misi, Liga, Teman streak, Lencana, Streak, Karakter. Layar "Progres" v2 digantikan hub ini.
- Halaman dalam memakai tombol kembali dan tetap menampilkan tab induknya; alur layar penuh (Tutup Hari, perayaan, onboarding) tanpa bilah tab.

## Fitur sebar dari mulut ke mulut (v6)

Baris "K" di halaman Desain dan layar W-01 sampai W-07 di Prototype. Penjelasan dan keputusan: `blueprint/10-alasan-masuk-dan-gamifikasi.md` bagian 9.

- **W-01 Bagikan kartu:** kartu pencapaian tanpa nominal (Streak, Level, Tahap, Cerita), saklar nama, tujuan bagikan.
- **W-02 Ajak teman:** hadiah dua arah berupa kosmetik dan pembeku streak, kode undangan, status undangan.
- **W-03 Cerita Uangku:** 4 kartu cerita bulanan tanpa nominal.
- **W-04 sampai W-07:** Komunitas (grup kecil tertutup), detail grup, Template, Tanya jawab terkurasi. Pengganti forum terbuka, yang ditunda.
- Pintu masuk: hub Capaian (bagian "Bersama"), tombol Bagikan di Hari tertutup dan Naik level, dan Teman streak.
