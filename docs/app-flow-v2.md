> **Partly superseded (2026-10-23).** Product direction and requirements now live in `product/PRD.md`; financial definitions in `architecture/financial-data-model.md`. File paths below refer to an older layout (`lib/features/...`; the app now uses `lib/feature/...`). Kept as history.

# Daily Rank v2 — Flow Aplikasi, Profiling Risiko & Daftar Fitur

Status: **Fase 1 selesai; Fase 2+ masih rencana.** Dokumen ini memperbarui `finance-product-blueprint.md`
pada bagian onboarding: sekarang assessment **mengukur tingkat agresivitas (profil risiko)** dan
**personality (persona gamifikasi)** pengguna, lalu seluruh aplikasi menyesuaikan diri.

---

## 1. Kondisi saat ini (hasil cek kode)

| Area | Yang sudah ada | Masalah |
| --- | --- | --- |
| Onboarding | `lib/features/onboarding/` — 11–14 pertanyaan pilihan, draft lokal 7 hari, `Personalization.derive` | Tidak ada skor; hasil hanya teks `track` mentah (mis. `invest_basics`); UI polos tanpa gamifikasi; tidak ada persona |
| Router | `app_router.dart` + `flow_guard.dart` — welcome → questions → register → setup | Jumlah pertanyaan di-hardcode (11/14) di router; route `/privacy`, `/web3-wallet` dipanggil dari Profile tapi **tidak terdaftar**; `QuestsPage` & `LeaderboardPage` tidak punya route |
| Setup | `finance/finance_page.dart` — dompet, saldo awal, tujuan, budget dalam 1 halaman | Satu form panjang, belum bertahap & belum dipersonalisasi |
| Gamifikasi | rank, XP, boss battle, gacha, streak, quest AI, reward ledger server (`202610060001_finance_p0.sql`) | Belum terhubung ke profil pengguna; boss battle masih data contoh |

---

## 2. Flow besar aplikasi

```mermaid
flowchart TD
    A[Buka app] --> B{Sesi aktif?}
    B -->|Ya| K{Profil & setup lengkap?}
    B -->|Tidak| C[Welcome / intro 3 slide]
    C -->|Sudah punya akun| L[Login]
    C -->|Mulai| D[Assessment: 5 bab, 11 pertanyaan]
    D --> E[Hasil: Profil Risiko + Persona Hero]
    E -->|Ulangi / ubah| D
    E --> F[Sign up - simpan hasil]
    F --> G{Verifikasi email?}
    G -->|Ya| H[Tunggu verifikasi]
    H --> I[Login sukses]
    G -->|Tidak| I
    L --> I
    I --> M[Sinkron draft assessment ke akun]
    M --> K
    K -->|Profil belum ada - user lama| D2[Ajak assessment - bisa ditunda]
    K -->|Setup belum| N[Setup bertahap 4 langkah]
    K -->|Lengkap| P[Home personal]
    N --> O[Quest pertama / tutorial]
    O --> P
    P --> Q[Loop harian: catat, quest, belajar]
    Q --> R[XP, streak, rank naik]
    R --> P
    P --> S[Review mingguan / bulanan]
    S --> T[Re-assessment tiap 6 bulan atau manual]
    T --> P
```

### Route yang diusulkan

| Route | Layar | Akses |
| --- | --- | --- |
| `/splash` | Pulihkan sesi | publik |
| `/welcome` | Intro 3 slide + CTA Mulai / Login | publik |
| `/onboarding/questions` | Assessment per bab | publik |
| `/onboarding/result` | Hasil profil + persona | publik |
| `/register`, `/login`, `/verify-email`, `/recover` | Auth | publik |
| `/setup` | Setup bertahap (stepper) | login |
| `/dashboard`, `/cashflow`, `/stats`, `/profile` | Tab utama | login |
| `/add-transaction`, `/scan-receipt` | Catat | login |
| `/quests`, `/learning`, `/goals`, `/leaderboard`, `/privacy`, `/web3-wallet`, `/profile/risk` | Subhalaman | login |

---

## 3. Assessment sebelum sign up — versi pendek (11 soal, ±2 menit) ✅ diimplementasikan

Definisi + poin ada di `lib/features/onboarding/assessment.dart`. Satu soal per layar, pilih = otomatis lanjut,
bisa kembali, lewati, dan dilanjutkan nanti (draft lokal 7 hari, `finance_assessment_v2`).

| Bab | ID | Pertanyaan | Poin |
| --- | --- | --- | --- |
| 🎯 Misi Utama | goal | Apa misi utamamu? (pengeluaran / dana darurat / utang / tabungan / investasi) | – |
| | horizon | Kapan misi itu ingin tercapai? | <1th 0 · 1–3 1 · 3–5 2 · >5 3 → kapasitas |
| 🏰 Kondisi Keuangan | income | Penghasilanmu biasanya? | belum ada 0 · tidak tetap 1 · tetap 2 · tetap+sampingan 3 |
| | needs | Setelah kebutuhan pokok & cicilan, uangmu…? | kurang/tunggakan 0 · pas 1 · ada sisa 2 · sisa banyak 3 |
| | reserve | Dana darurat cukup berapa lama? | belum 0 · <3 bln 1 · 3–6 bln 2 · >6 bln 3 |
| 📜 Uji Pengetahuan | quiz_return | Imbal hasil tinggi biasanya berarti…? | benar 1 |
| | quiz_diversify | Diversifikasi artinya…? | benar 1 |
| 🔥 Sikap Risiko | drop | Investasi turun 20% sebulan, kamu…? | jual semua 0 · sebagian 1 · diam 2 · beli lagi 3 |
| | priority | Mana yang paling kamu pilih? | tidak boleh berkurang 0 · > inflasi 1 · seimbang 2 · tumbuh maksimal 3 |
| 🎮 Gaya Main | style | Cara dibantu yang paling cocok? | → persona |
| | intensity | Berapa quest per hari? ringan 1 / standar 3 / hardcore 5 | → jumlah quest |

Dihapus dari versi panjang: usia, porsi cicilan, tanggungan, self-report & pengalaman investasi, kuis inflasi,
skenario ke-3/4, motivasi, pengingat (pengingat dipindah ke setup).

## 4. Rumus profil

```text
capacity    = poin(horizon, income, needs, reserve) / 12 × 100
willingness = poin(drop, priority) / 6 × 100
literacy    = kuis benar / 2 × 100
riskScore   = min(capacity, willingness)
if needs == kurang || reserve == belum:  riskScore = min(riskScore, 20)   // fondasi lemah
if literacy < 100:                       riskScore = min(riskScore, 60)   // max Moderat
soal dilewati = 0 poin (paling hati-hati) + ditandai "incomplete"
potential   = willingness   → tampil "🔒 terkunci" jika levelnya lebih tinggi
```

| riskScore | Profil Risiko | Ikon |
| --- | --- | --- |
| 0–20 | Konservatif | 🛡️ |
| 21–40 | Moderat Konservatif | 🌿 |
| 41–60 | Moderat | ⚖️ |
| 61–80 | Moderat Agresif | 🔥 |
| 81–100 | Agresif | ⚡ |

### Persona Hero

Persona dari soal `style`: santai → Guardian · checklist → Strategist · belajar → Explorer · tantangan → Challenger.

| Persona | Pemicu | Pengalaman di app |
| --- | --- | --- |
| 🛡️ **Guardian** — si penjaga | Langkah santai, intensitas ringan | Quest ringan, streak lembut (ada freeze), tone menenangkan, fokus dana darurat |
| 📜 **Strategist** — si perencana | Checklist & rencana | Budget per kategori, checklist harian, laporan detail, milestone jelas |
| 🧭 **Explorer** — si penjelajah | Belajar sambil coba | Kartu belajar, simulasi investasi virtual, quiz, unlock materi |
| ⚔️ **Challenger** — si penantang | Tantangan + peringkat | Boss battle, weekly challenge, leaderboard (opt-in), badge langka |

Hasil akhir = **Persona × Profil Risiko**, contoh: *"Explorer ⚖️ Moderat — Penjelajah Seimbang"*.

### Layar hasil (sebelum sign up)

1. Animasi "card reveal" persona + profil risiko (gaya kartu karakter RPG).
2. 3 bar stat: Kapasitas, Keberanian, Literasi.
3. Alasan singkat (2–3 poin dari jawaban) + gap insight bila ada.
4. "Starter pack": 3 quest pertama & jalur belajar sesuai profil.
5. Disclaimer: *profil edukatif, bukan rekomendasi produk/asesmen resmi OJK.*
6. CTA **"Simpan karakterku — Buat akun"**, sekunder "Ubah jawaban".

---

## 5. Bagaimana profil menyesuaikan aplikasi

| Area | Konservatif / Mod. Konservatif | Moderat | Mod. Agresif / Agresif |
| --- | --- | --- | --- |
| Fokus Home | Dana darurat, arus kas, utang | Tabungan tujuan + mulai investasi | Target investasi & pertumbuhan net worth |
| Quest pool | Catat harian, no-spend day, cicilan lunas | Budget 50/30/20, top-up tujuan | Rutin investasi (DCA), review portofolio, rebalancing |
| Materi belajar | Dasar budgeting, dana darurat, inflasi | Reksa dana, obligasi, diversifikasi | Saham, valuasi dasar, manajemen risiko |
| Simulasi investasi (virtual) | Contoh alokasi 80% pendapatan tetap / 20% campuran | 50 / 50 | 20 / 80 saham — dengan peringatan volatilitas |
| Boss battle | Tagihan & cicilan | Tagihan + target tabungan | Target investasi bulanan |

| Area | Diatur oleh persona & intensitas |
| --- | --- |
| Jumlah quest harian | Ringan 1 · Standar 3 · Hardcore 5 |
| Tone notifikasi | Guardian lembut · Strategist ringkas · Explorer rasa ingin tahu · Challenger kompetitif |
| Widget Home | Strategist: budget bar · Explorer: kartu belajar · Challenger: rank & boss · Guardian: streak & safe zone |
| Fitur sosial | Leaderboard hanya ditawarkan ke Challenger, tetap opt-in |

Aturan pengaman: intensitas tidak pernah menaikkan nominal/risiko; XP tidak diberikan untuk besar uang atau
keberanian risiko; profil tidak berubah diam-diam — perubahan selalu lewat re-assessment yang disetujui pengguna.

---

## 6. Setup setelah sign up (stepper 4 langkah, bisa skip)

1. **Konfirmasi karakter** — tampilkan hasil assessment yang tersinkron.
2. **Dompet pertama** — nama + saldo awal (opsional, bukan pemasukan).
3. **Misi utama** — detail target dari G1 (nominal & tenggat opsional).
4. **Budget & pengingat** — template budget sesuai profil, izin notifikasi bila P4 ≠ Tidak.
→ Quest pertama otomatis muncul + XP sambutan.

---

## 7. Daftar fitur

Status: **Ada** = kode ditemukan · **Revisi** = ada tapi perlu diubah · **Baru** = belum ada.
Prioritas: **P0** = rilis berikutnya · **P1** = setelah P0 stabil · **P2** = eksplorasi.

### A. Onboarding & profil
| # | Fitur | Status | Prio |
| --- | --- | --- | --- |
| A1 | Welcome intro 3 slide | Revisi | P0 |
| A2 | Assessment 5 bab dengan progress, back, resume, skip | Revisi | P0 |
| A3 | Scoring engine (kapasitas, keberanian, literasi, risk score) — fungsi murni + unit test | Baru | P0 |
| A4 | Persona engine (Guardian/Strategist/Explorer/Challenger) | Baru | P0 |
| A5 | Layar hasil card-reveal + alasan + gap insight + starter pack | Baru | P0 |
| A6 | Sinkron draft → tabel `risk_profiles` setelah sign up (idempoten) | Baru | P0 |
| A7 | Halaman "Profil Risiko-ku" + re-assessment (manual / tiap 6 bulan) | Baru | P1 |
| A8 | Unlock profil lewat quest (gap insight) | Baru | P1 |

### B. Auth & setup
| # | Fitur | Status | Prio |
| --- | --- | --- | --- |
| B1 | Register / login / verifikasi / lupa password | Ada | P0 cek |
| B2 | Router guard berbasis state (hapus hardcode jumlah soal) | Revisi | P0 |
| B3 | Daftarkan route yang hilang (`/privacy`, `/web3-wallet`, `/quests`, `/leaderboard`) | Revisi (bug) | P0 |
| B4 | Setup stepper 4 langkah | Revisi | P0 |
| B5 | Ajakan assessment untuk user lama | Baru | P0 |

### C. Keuangan inti
| # | Fitur | Status | Prio |
| --- | --- | --- | --- |
| C1 | Catat transaksi manual, kategori, dompet, transfer | Ada | P0 |
| C2 | Teks cepat & scan struk AI | Ada | P1 hardening |
| C3 | Tujuan finansial + milestone | Revisi | P0 |
| C4 | Budget per kategori dengan template sesuai profil | Revisi | P0 |
| C5 | Tagihan / cicilan nyata (boss battle) — ganti data contoh | Revisi | P1 |
| C6 | Statistik & review mingguan/bulanan | Ada | P0 revisi |
| C7 | Backup / export / import | Ada | P1 |
| C8 | Net worth | Ada | P1 |

### D. Gamifikasi
| # | Fitur | Status | Prio |
| --- | --- | --- | --- |
| D1 | XP, level, financial rank (satu sumber, ledger server) | Ada | P0 konsolidasi |
| D2 | Quest harian dari pool sesuai profil + persona + intensitas | Revisi | P0 |
| D3 | Streak + streak freeze | Ada | P0 |
| D4 | Badge & achievement (termasuk "Profil naik") | Ada sebagian | P1 |
| D5 | Boss battle bulanan | Revisi | P1 |
| D6 | Leaderboard opt-in (Challenger) | Ada | P2 |
| D7 | Gacha — hanya kosmetik, tanpa XP acak | Ada | P2 |

### E. Edukasi & investasi
| # | Fitur | Status | Prio |
| --- | --- | --- | --- |
| E1 | Jalur belajar per profil + kuis | Revisi (`learning_page`) | P0 |
| E2 | Simulasi investasi uang virtual sesuai profil | Baru | P1 |
| E3 | AI coach (template, tidak mengubah profil/uang) | Ada (AI quest) | P2 |

### F. Lainnya
| # | Fitur | Status | Prio |
| --- | --- | --- | --- |
| F1 | Pengingat sesuai jam & tone persona | Ada | P0 integrasi |
| F2 | Privasi, edit profil, hapus akun & data | Ada sebagian | P0 |
| F3 | Login Google & Web3 wallet + pelacakan on-chain otomatis (`docs/auth-web3-tracking.md`) | Ada | P0 |
| F4 | Kategori life-RPG non-finansial (career/health/…) | Ada | Opsional, khusus Premium (lihat §7G) |

---

### G. Langganan (Premium)

Model freemium: semua fitur keuangan inti tetap **gratis**; Premium menambah kenyamanan & konten,
bukan membuka "keuntungan finansial" atau XP lebih banyak (pay-to-win dilarang).

| # | Fitur | Status | Prio |
| --- | --- | --- | --- |
| G1 | Model `Entitlement` (free / premium, masa berlaku) + `SubscriptionService` | Baru | P1 |
| G2 | Paywall / halaman paket (bulanan & tahunan, trial 7 hari) | Baru | P1 |
| G3 | Pembayaran: Google Play Billing & App Store via `in_app_purchase` atau RevenueCat; validasi struk di server (Supabase Edge Function) | Baru | P1 |
| G4 | Tabel `subscriptions` (user_id, product_id, status, expires_at, source) — hanya server yang menulis | Baru | P1 |
| G5 | Feature gate `isPremium` di router & UI, dengan teaser terkunci | Baru | P1 |
| G6 | Restore purchase, kelola/batalkan langganan, grace period | Baru | P1 |

| Gratis | Premium |
| --- | --- |
| Assessment + profil risiko + persona | **Life RPG Pack** — kategori Career, Habit, Health, Knowledge (opsional, bisa dinyalakan/dimatikan di Profile) |
| Catat transaksi, dompet, budget, tujuan | Scan struk AI tanpa batas (gratis: kuota per bulan) |
| Quest harian, XP, rank, streak | AI coach & quest AI personal |
| Materi belajar dasar | Materi lanjutan + simulasi portofolio virtual |
| Statistik bulanan | Statistik lanjutan, export CSV/PDF, backup cloud otomatis |
| 2 dompet | Dompet tak terbatas, tema & avatar kosmetik eksklusif |

Aturan: data life-RPG lama tidak dihapus saat langganan berakhir — hanya disembunyikan dan kembali saat
berlangganan lagi. Leaderboard tidak membedakan free/premium.

## 8. Data baru

Fase 1 menyimpan jawaban + snapshot skor di `finance_plans.data` (`answers`, `riskProfile`, `assessmentVersion: 2`) lewat RPC `save_finance_plan` yang sudah ada. Jawaban v1 lama dianggap belum punya karakter dan diajak mengulang. Tabel khusus di bawah dipakai ketika butuh validasi skor di server & riwayat profil (Fase 4).

| Tabel | Field inti |
| --- | --- |
| `risk_profiles` | user_id (PK), answers jsonb, capacity, willingness, literacy, risk_score, risk_level, persona, intensity, reason_codes text[], rule_version, completed_at, next_review_at |
| `risk_profile_history` | id, user_id, snapshot jsonb, created_at — riwayat untuk menampilkan "profil naik" |

RLS per pengguna, penulisan lewat RPC `save_risk_profile` (validasi + hitung ulang skor di server agar klien
tidak bisa memalsukan). Draft lokal tetap memakai `DraftStore` dengan `version: 2`.

### Struktur kode
```text
lib/features/onboarding/
  data/questions.dart            // definisi 5 bab + poin
  domain/risk_scoring.dart       // fungsi murni capacity/willingness/literacy/riskScore
  domain/persona.dart            // persona engine
  domain/risk_profile.dart       // model hasil
  draft_store.dart               // v2
  pages/welcome_page.dart
  pages/assessment_page.dart
  pages/result_page.dart
  widgets/question_card.dart, chapter_progress.dart, profile_reveal_card.dart, stat_bar.dart
lib/features/profile/pages/risk_profile_page.dart
lib/core/services/risk_profile_service.dart
test/onboarding/risk_scoring_test.dart, persona_test.dart
supabase/migrations/2026100700xx_risk_profiles.sql
```

---

## 9. Tahap implementasi

1. **Fase 1 — Onboarding baru ✅ selesai:** 11 soal, scoring + persona (unit test), welcome 3 slide,
   layar hasil (kartu hero, stat bar, profil terkunci, starter quest), sinkron ke `finance_plans` versi 2,
   guard router pakai flag `complete`, route `/quests` `/leaderboard` `/privacy` `/web3-wallet` didaftarkan.
2. **Fase 2 — Setup & personalisasi (B4, B5, C3, C4, D2, E1, F1):** stepper, home & quest menyesuaikan profil;
   sembunyikan kategori life-RPG dari Home secara default.
3. **Fase 3 — Langganan (G1–G6) + Life RPG Pack sebagai fitur Premium opsional.**
4. **Fase 4 — Progres profil (A7, A8, D4, D5, C5):** re-assessment, unlock profil, boss battle nyata.
5. **Fase 5 — P2:** leaderboard, gacha kosmetik, Web3.

## 10. Keputusan

- ✅ 5 level profil risiko dengan pengaman & disclaimer edukatif.
- ✅ Versi pendek (11 soal).
- ✅ Life-RPG non-finansial jadi opsional & bagian dari Premium.
- ⏳ Pilih penyedia pembayaran: RevenueCat (lebih cepat, ada biaya di atas omzet tertentu) vs `in_app_purchase` + validasi sendiri.
- ⏳ Harga paket bulanan/tahunan.
