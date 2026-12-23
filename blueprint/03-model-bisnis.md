# 03 · Model bisnis — Daily Rank

Status: **DRAFT v0.1 (2026-11-01)**. Label bukti seperti di `02-target-market.md`: **[Sumber]**, **[Hitung]**, **[Asumsi]**,
**[Hipotesis]**, ditambah **[Verifikasi]** = fakta eksternal yang saya ingat tetapi belum saya periksa; cek sebelum dipakai.

Intinya: *angka di dokumen ini adalah kerangka hitung, bukan prakiraan.* Semua input kunci (harga, konversi, churn, biaya
infrastruktur) belum punya data. Gunakan rumusnya, isi dengan data beta.

---

## 1. Model: freemium yang adil

Prinsip (dari PRD dan `docs/app-flow-v2.md` §7G): **semua fitur keuangan inti gratis.** Premium menjual kenyamanan dan kedalaman,
bukan keuntungan finansial atau XP lebih banyak (pay-to-win dilarang).

| Lapisan | Isi | Alasan |
|---|---|---|
| **Gratis** | Assessment dan persona; catat transaksi, transfer, rekening, anggaran, tujuan, kekayaan bersih; impor dan tangkap notifikasi; tinjauan mingguan; XP, rank, streak, quest; materi dasar; **ekspor data mentah** | Inti nilai dan alasan orang bertahan. Ekspor data adalah hak pengguna (REQ-SEC-04) |
| **Premium** (usulan) | Scan struk AI tanpa batas (gratis: kuota bulanan), asisten AI dan quest personal, laporan lanjutan dan ekspor PDF berformat, cadangan cloud otomatis, tema dan avatar kosmetik, materi lanjutan dan simulasi portofolio virtual, Life RPG Pack (opsional) | Semuanya kenyamanan atau kedalaman. Tidak ada yang mengubah hasil hitungan atau peringkat |

### Koreksi atas rancangan lama (perlu keputusan Anda)
`docs/app-flow-v2.md` §7G membatasi **gratis = 2 dompet** dan menaruh **ekspor CSV/PDF** di Premium. Dua hal itu bertabrakan dengan
dokumen yang lebih baru:

1. PRD §3 dan REQ-ONB-02: inti harus berguna penuh. Orang dengan bank, e-wallet, tunai, tabungan, dan kartu kredit butuh lebih dari
   2 rekening; batas 2 memotong gambaran kekayaan bersih yang menjadi janji utama.
2. REQ-SEC-04: ekspor data yang dapat dibaca mesin harus tersedia untuk semua pengguna. Kewajiban terkait hak subjek data di UU PDP
   perlu dikonfirmasi dengan penasihat hukum **[Verifikasi]**.

**Rekomendasi:** jangan batasi jumlah rekening atau transaksi di paket gratis. Batasi kenyamanan (AI tanpa batas, laporan berformat,
cadangan otomatis). Ekspor mentah tetap gratis; hanya laporan PDF berformat yang Premium.

## 2. Sumber pendapatan dan yang sengaja ditolak

| Sumber | Status | Catatan |
|---|---|---|
| Langganan Premium (bulanan dan tahunan, uji coba 7 hari) | **Utama** | Lewat Google Play Billing / App Store; validasi struk di server (rencana G1–G6) |
| Kemitraan edukasi dengan lembaga resmi | Mungkin, nanti | Harus mematuhi POJK 6/2026: ungkap hubungan dan komisi |
| B2B2C (perusahaan atau kampus menawarkan sebagai benefit) | Opsi fase 3 | Butuh tim penjualan; jangan dikejar sebelum retensi terbukti |
| **Menjual data pengguna** | **Ditolak** | Bertentangan dengan nilai privasi dan UU PDP |
| **Iklan** | **Ditolak** | Merusak kepercayaan pada aplikasi keuangan |
| **Komisi dari produk keuangan** (reksa dana, pinjaman, asuransi) | **Ditolak untuk sekarang** | Konflik kepentingan dan risiko perizinan; POJK 6/2026 mewajibkan pengungkapan komisi dan izin untuk rekomendasi produk pasar modal |

## 3. Harga (hipotesis yang harus diuji)

Jangkar harga pesaing, dari **satu** sumber sekunder (Zhaya.id) **[Verifikasi]**: Wallet Rp600 ribu/tahun · Money Lover Rp50 ribu/bulan ·
Finansialku Rp99 ribu/bulan · Spendee Rp80 ribu/bulan.

| Paket | Usulan awal [Hipotesis] | Logika |
|---|---|---|
| Premium bulanan | Rp 29.000 – 49.000 | Di bawah rata-rata pesaing berbayar di atas |
| Premium tahunan | Rp 249.000 – 399.000 | Diskon setara 2–4 bulan gratis |

Jangan menetapkan harga sebelum uji. Metode yang diusulkan (H5, `02-target-market.md` §7):

1. **Van Westendorp**: empat pertanyaan harga ke ≥ 100 responden segmen A dan B (terlalu murah, murah, mahal, terlalu mahal).
2. **Uji pra-pendaftaran Premium** di beta: klik "Coba Premium" dengan harga berbeda per kelompok, ukur klik dan pendaftaran.
3. Kriteria lolos: kisaran harga yang diterima menutup biaya per pengguna berbayar (§5) dengan margin.

## 4. Ekonomi per pengguna: rumus dan contoh ilustrasi

Rumus:

```
ARPPU bersih/bulan = harga × (1 − biaya toko) × (1 − pajak yang berlaku)
LTV                = ARPPU bersih × margin kotor ÷ churn bulanan
Batas CAC (per pengguna berbayar) = LTV ÷ 3                      (aturan umum; [Asumsi])
Titik impas MAU    = biaya tetap bulanan ÷ (konversi × ARPPU bersih − biaya variabel per MAU)
```

Contoh ilustrasi. **Semua input adalah [Asumsi]; jangan dikutip sebagai prakiraan.**

| Input | Konservatif | Dasar | Optimistis |
|---|---|---|---|
| MAU | 5.000 | 5.000 | 5.000 |
| Konversi ke berbayar | 2% | 4% | 6% |
| Harga bulanan | Rp 29.000 | Rp 29.000 | Rp 29.000 |
| Pengguna berbayar [Hitung] | 100 | 200 | 300 |
| Pendapatan kotor/bulan [Hitung] | Rp 2,90 juta | Rp 5,80 juta | Rp 8,70 juta |
| Biaya toko 15% [Verifikasi] | −Rp 0,44 juta | −Rp 0,87 juta | −Rp 1,31 juta |
| **Pendapatan setelah biaya toko** [Hitung] | **Rp 2,47 juta** | **Rp 4,93 juta** | **Rp 7,40 juta** |

Pembacaan jujur: pada 5.000 MAU, pendapatan berlangganan berada di kisaran **Rp 2,5–7,4 juta/bulan**. Itu cukup menutup
infrastruktur (§5) tetapi **tidak** menggaji tim. Model ini hanya menarik jika MAU tumbuh ke puluhan ribu atau harga/konversi
lebih baik dari asumsi. Karena itu retensi dan konversi harus dibuktikan sebelum belanja akuisisi besar.

Contoh LTV dan batas CAC (churn 8%/bulan [Asumsi], margin 100% sebelum biaya variabel):
- LTV = Rp 29.000 × 0,85 ÷ 0,08 ≈ **Rp 308.000** [Hitung]
- Batas CAC per pengguna berbayar = 308.000 ÷ 3 ≈ **Rp 103.000** [Hitung]
- Bila konversi 4%, batas biaya per pengguna aktif kira-kira 4% × 103.000 ≈ **Rp 4.100** [Hitung, pendekatan kasar]

Artinya: kanal berbayar yang biayanya jauh di atas beberapa ribu rupiah per pengguna aktif tidak akan balik modal pada asumsi ini.
Itulah alasan strategi `04-go-to-market.md` bertumpu pada kanal organik dan rujukan di awal.

## 5. Struktur biaya

| Biaya | Sifat | Catatan |
|---|---|---|
| Infrastruktur Supabase (basis data, egress, fungsi) | Tetap + naik dengan data | Lihat `architecture/scale-and-reliability.md` §6b. **Cek halaman harga terbaru** sebelum menghitung **[Verifikasi]**; saya tidak mengutip angka |
| Biaya AI (`ai-proxy`, kuota harian per pengguna) | Variabel per pengguna aktif | Hitung: token per permintaan × harga × permintaan per pengguna per hari. Kuota sudah membatasi batas atas |
| Biaya toko (Play, App Store) | Persentase dari langganan | 15% adalah asumsi **[Verifikasi]** |
| Pajak atas layanan digital | Persentase | Tarif dan siapa yang memungut perlu dicek **[Verifikasi]** |
| Dukungan pelanggan | Naik dengan pengguna | Mulai dari pusat bantuan dan FAQ; jangan menjanjikan SLA yang tidak sanggup dipenuhi |
| Hukum dan kepatuhan | Lump sum + berkala | Tinjauan UU PDP, POJK 6/2026, kebijakan Play (lihat `05-risiko-kepatuhan.md`) |
| Pemasaran | Variabel, dibatasi batas CAC | §4 |
| Keamanan | Lump sum + berkala | Uji penetrasi sebelum rilis publik (O di `05-risiko-kepatuhan.md`) |

## 6. Metrik bisnis yang dipantau

| Metrik | Definisi | Kapan dimulai |
|---|---|---|
| Konversi ke berbayar | Pengguna berbayar ÷ MAU, per kohort | Setelah Premium ada |
| Churn bulanan berbayar | Pengguna berbayar yang berhenti ÷ berbayar di awal bulan | idem |
| ARPPU bersih | Pendapatan setelah biaya toko ÷ pengguna berbayar | idem |
| LTV dan CAC | Rumus §4 dengan data nyata | Setelah ≥ 3 bulan kohort |
| Biaya per MAU | (Infrastruktur + AI) ÷ MAU | Sejak beta |
| Rasio Premium dari rujukan | Berbayar yang datang dari undangan ÷ total berbayar | Sejak rujukan aktif |

## 7. Risiko model bisnis

| Risiko | Dampak | Mitigasi |
|---|---|---|
| Daya bayar segmen muda rendah | Konversi di bawah 2% | Uji harga dini; paket tahunan; pertimbangkan B2B2C |
| Premium terasa memotong inti | Reputasi buruk | Aturan §1: inti gratis, tanpa batas rekening |
| Biaya AI melonjak | Margin tergerus | Kuota harian, model murah untuk tugas ringan, cache |
| Kebijakan toko berubah | Biaya naik atau fitur ditolak | Pantau kebijakan; jangan bergantung satu kanal pembayaran |
| Ketergantungan pada satu pengembang/pemilik | Risiko operasional | Dokumentasi (folder ini, `architecture/`), CI, runbook |

## 8. Langkah berikutnya

1. Selesaikan H1–H2 (wawancara) dan H3 (beta tertutup) **sebelum** membangun penagihan.
2. Jalankan uji harga H5 di beta.
3. Putuskan K-3 (harga) setelah ada data, bukan sebelumnya.
4. Isi §4 dan §5 dengan angka nyata (konversi, churn, biaya per MAU) dan perbarui dokumen ini.
