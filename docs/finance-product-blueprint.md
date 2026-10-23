> **Partly superseded (2026-10-23).** Product direction and requirements now live in `product/PRD.md`; financial definitions in `architecture/financial-data-model.md`. File paths below refer to an older layout (`lib/features/...`; the app now uses `lib/feature/...`). Kept as history.

# Daily Rank — Blueprint produk keuangan bergamifikasi

Status: USULAN UNTUK REVIEW, bukan implementasi dan bukan asesmen investasi tervalidasi.

## 1. Arah produk dan batas lingkup

Aplikasi membantu pengguna memahami arus uang, membangun kebiasaan, dan mencapai tujuan finansial melalui misi dan progres. Gamifikasi mendukung pengelolaan uang; bukan mendorong transaksi, belanja, atau spekulasi agar naik level.

Asumsi awal yang perlu disetujui: target pengguna dewasa, bahasa utama Indonesia, pencatatan manual sebagai fondasi MVP, tanpa transaksi investasi/bank otomatis. Nama brand final belum diputuskan: folder daily-rank, package life_rank, dan UI kavushion masih berbeda.

Pisahkan empat hal berikut:
- **Gaya motivasi:** cara pengguna ingin dibantu: terstruktur, santai, eksploratif, kompetitif.
- **Intensitas tantangan:** ringan, standar, intensif; pilihan pengguna, bisa diubah kapan pun.
- **Literasi:** materi yang sudah dipahami, bukan sekadar pengakuan pernah investasi.
- **Preferensi dan kesiapan risiko:** kenyamanan menghadapi ketidakpastian versus kondisi keuangan dan horizon tujuan. Jangan digabung menjadi satu label kepribadian.

Pengguna yang suka tantangan belum tentu siap mengambil risiko investasi. MVP mempersonalisasi edukasi dan kebiasaan, bukan menentukan pembelian produk, alokasi aset, atau menjanjikan return.

## 2. Temuan dari kode yang diperiksa

Ini inspeksi statis, bukan klaim seluruh fitur berjalan di perangkat atau backend.

| Area | Bukti lokal | Implikasi |
| --- | --- | --- |
| Alur awal | `lib/features/auth/pages/splash_page.dart`: sesi aktif ke dashboard, selain itu login | Sisipkan welcome dan assessment untuk pengguna baru |
| Guard | `lib/core/router/app_router.dart`: public hanya splash/login/register | Tambahkan state onboarding, verifikasi, setup; hindari redirect loop |
| Registrasi | `lib/features/auth/providers/auth_provider.dart`: register mengembalikan false ketika email confirmation dibutuhkan | Ganti kontrak hasil menjadi success / needsVerification / failure; false bukan selalu gagal |
| Profil | `lib/core/models/user_models.dart`: profil hanya identitas dasar; stats memuat lima kategori XP | Personalisasi perlu model terpisah; data XP lama tidak dihapus |
| Progression | `lib/core/constants/financial_progression.dart`: tier berbasis XP finansial | Jadikan satu sumber progression setelah audit semua award path |
| Boss battle | `lib/features/cashflow/providers/boss_battle_provider.dart`: tagihan contoh di constructor | Jangan tampilkan sebagai tagihan nyata; perlu persistensi dan empty state |
| Gacha | `lib/features/cashflow/providers/gacha_provider.dart`: tiket awal testing, state tiket di memori, hadiah XP acak | Keluarkan dari MVP; jangan jadikan XP acak sebagai kemajuan finansial |
| Leaderboard | `docs/leaderboard-web3.md`: total lima XP, anonim default, proteksi anti-cheat belum lengkap | Tunda kompetisi publik sampai scoring server dan opt-in beres |
| Fitur pendukung | Folder cashflow, wallet, receipt, reminder, backup, stats, quests, Web3 tersedia | Keberadaan file tidak sama dengan acceptance test lulus |

Repository sudah memiliki perubahan lokal sebelum pekerjaan ini. Blueprint tidak mengubah atau membatalkan perubahan tersebut.

## 3. Flow menyeluruh

```mermaid
flowchart TD
    A[Buka aplikasi] --> B{Pulihkan sesi dan state}
    B -->|Belum login| C[Welcome]
    C -->|Sudah punya akun| L[Login]
    C -->|Mulai| D[Penjelasan penggunaan jawaban]
    D --> E[Pertanyaan basic dan cabang relevan]
    E --> F[Ringkasan personalisasi dan alasannya]
    F -->|Ubah jawaban| E
    F --> G[Signup untuk menyimpan progres]
    G --> H{Perlu verifikasi email?}
    H -->|Ya| I[Menunggu verifikasi + kirim ulang]
    I --> J[Sesi terverifikasi]
    H -->|Tidak| J
    L --> J
    B -->|Sesi aktif| K{State setup akun}
    J --> M[Konfirmasi simpan draft ke akun]
    M --> K
    K -->|Belum selesai| N[Setup dompet dan tujuan]
    K -->|Selesai| P[Home personal]
    N --> O[Misi pertama]
    O --> P
    P --> Q[Catat / review / belajar]
    Q --> R[Validasi aktivitas dan reward]
    R --> S[Progres + langkah berikutnya]
    S --> P
    P --> T[Review mingguan]
    T --> U[Sesuaikan rencana dengan persetujuan]
    U --> P
```

### State dan navigasi yang diusulkan

| State | Tujuan utama | Perilaku penting |
| --- | --- | --- |
| resolving | `/splash` | Tunggu pemulihan sesi; timeout menampilkan retry, bukan asumsi logout |
| anonymous_new | `/welcome` | Tombol Mulai dan Sudah punya akun |
| assessment_in_progress | `/onboarding/questions` | Back, edit, lanjutkan draft, lewati pertanyaan sensitif |
| assessment_complete | `/onboarding/result` | Hasil sementara + alasan + CTA signup |
| registration_pending | `/register` | Direct link pengguna baru kembali ke assessment; login tetap bebas |
| verification_pending | `/verify-email` | Status jelas, cooldown resend, ubah email; draft tidak hilang |
| authenticated_no_profile | `/setup` | Sinkronisasi draft dengan retry idempoten |
| authenticated_setup_incomplete | `/setup` | Lanjut dari checkpoint; saldo boleh ditunda |
| ready | `/dashboard` | Dashboard sesuai data nyata, bukan placeholder nominal |

- Pengguna lama tidak dipaksa mengulang signup. Beri ajakan assessment yang dapat ditunda; default pengalaman netral.
- Deep link email harus diproses sebelum guard biasa, kemudian diarahkan sesuai sesi dan setup. Deep link tidak boleh melewati otorisasi.
- Draft sebelum signup disimpan lokal dengan versi skema dan waktu kedaluwarsa. Usulan TTL tujuh hari; tanpa email, password, nominal uang, atau jawaban mentah di analytics. Sediakan Hapus jawaban.
- Jangan menganggap storage lokal terenkripsi. Pilih proteksi platform sebelum menyimpan jawaban sensitif; untuk MVP kumpulkan rentang/status saja dan jelaskan penyimpanan di perangkat.
- Gagal signup tidak menghapus draft. Draft baru dihapus setelah server mengonfirmasi simpan ke akun yang benar atau pengguna meminta penghapusan.
- Jika masuk ke akun yang sudah punya assessment, minta konfirmasi mengganti; jangan overwrite diam-diam.
- Verifikasi pada perangkat lain tanpa draft tetap berhasil; pengguna dapat melengkapi assessment setelah login. Jangan klaim sinkronisasi lintas perangkat sebelum akun ada.
- Logout membersihkan cache terkait akun; draft anonim tidak boleh otomatis menempel ke pengguna berikutnya.

## 4. Pertanyaan sebelum signup

Target UX: singkat, satu topik per layar, indikator progres mengikuti percabangan. Pertanyaan finansial sensitif boleh dijawab “belum tahu” atau “lewati”; jangan mengartikan kosong sebagai kondisi aman.

| ID | Pertanyaan dan opsi | Dipakai untuk |
| --- | --- | --- |
| Q01 | “Apa tujuan utamamu?” Rapikan pengeluaran / dana darurat / kurangi utang / target tabungan / belajar investasi | Pilih satu tujuan utama; tujuan tambahan setelah setup |
| Q02 | “Kapan ingin mencapai tujuan itu?” Di bawah setahun / satu sampai tiga tahun / lebih dari tiga tahun / belum tahu | Horizon per tujuan, bukan identitas permanen |
| Q03 | “Yang paling menyulitkan sekarang?” Lupa mencatat / belanja impulsif / pendapatan tidak tetap / kewajiban menumpuk / bingung mulai / lainnya | Urutan misi pertama dan tone bantuan |
| Q04 | “Seberapa paham investasi?” Belum pernah belajar / tahu dasar / pernah mencoba / terbiasa | Self-report literasi, belum dianggap bukti kemampuan |
| Q05 | “Penghasilanmu biasanya?” Tetap / berubah-ubah / belum ada / lewati | Jadwal review dan fleksibilitas rencana |
| Q06 | “Bagaimana kondisi kebutuhan pokok dan kewajibanmu?” Terpenuhi / kadang sulit / sedang tertunggak / lewati | Penanda kebutuhan stabilisasi, tanpa memaksa nominal |
| Q07 | “Sudah punya cadangan untuk kebutuhan mendadak?” Belum / ada tetapi terbatas / merasa cukup / belum tahu / lewati | Penanda awal; cukup masih self-report dan perlu konteks setelah signup |
| Q08 | “Cara dibantu yang paling cocok?” Checklist dan rencana / langkah kecil tanpa tekanan / belajar sambil mencoba / tantangan pribadi | Gaya motivasi, dapat dipilih ulang |
| Q09 | “Seberapa intens tantangan yang kamu mau?” Ringan / standar / intensif | Tempo aktivitas; bukan toleransi risiko |
| Q10 | “Pengingat seperti apa?” Tidak dulu / pilih waktu sendiri | Preferensi awal; izin OS baru diminta setelah signup dan pengguna mengaktifkan fitur |
| Q11 | Cabang minat investasi: “Kalau nilai investasi simulasi turun sementara, apa responsmu?” Sangat tidak nyaman / ingin pahami dulu / cukup nyaman dengan ketidakpastian / belum tahu | Sinyal kenyamanan risiko sementara, bukan rekomendasi transaksi |
| Q12 | Cabang minat investasi: cek pemahaman singkat “Apakah potensi hasil lebih tinggi berarti tanpa risiko?” dan “Apakah menyebar investasi menghilangkan seluruh risiko?” Jawaban ya / tidak / belum tahu | Validasi dasar: keduanya tidak; sertakan penjelasan belajar setelah submit |

Q11–Q12 muncul jika Q01 belajar investasi atau pengguna memilih ingin materi investasi setelah Q04. Selain itu lewati dan tandai risiko belum dinilai. Selalu beri alasan kenapa sebuah pertanyaan ditanyakan.

### Contoh layar hasil

**Gaya belajarmu: Bertahap dan terstruktur**
- Fokus awal: memahami pengeluaran harian.
- Tempo: ringan, sesuai pilihanmu.
- Materi awal: dasar keuangan; materi investasi tersedia saat kamu ingin belajar.
- Alasan: kamu memilih checklist dan masih ingin memahami dasar investasi.
- Status risiko: belum dinilai / jawaban awal, bukan profil investasi resmi.
- CTA: “Simpan rencanaku — buat akun”; sekunder: “Ubah jawaban”.

Hindari label menghakimi seperti boros, miskin, penakut, atau gagal. Gaya motivasi adalah preferensi pengalaman, bukan diagnosis psikologis.

## 5. Aturan personalisasi yang bisa diimplementasikan

Gunakan rule engine deterministik untuk MVP. AI opsional hanya menyusun bahasa dari template tervalidasi, bukan menetapkan risiko, nominal, atau reward.

### Output model

`primaryGoal`, `goalHorizon`, `painPoint`, `literacySelfReport`, `knowledgeCheck`, `incomePattern`, `essentialNeedsStatus`, `reserveStatus`, `motivationStyle`, `challengeIntensity`, `riskComfort`, `riskAssessmentStatus`, `learningTrack`, `reasonCodes`, `assessmentVersion`, `completedAt`.

### Urutan aturan

1. Jawaban kosong/kontradiktif → `riskAssessmentStatus=insufficient`; tampilkan edukasi umum dan opsi melengkapi, bukan tebakan agresivitas.
2. Kebutuhan pokok sulit atau kewajiban tertunggak → `learningTrack=stabilize`; misi memetakan arus kas dan kewajiban. Minat risiko tinggi tidak boleh mengalahkan aturan ini.
3. Tidak ada cadangan atau cadangan belum diketahui → prioritaskan pemahaman cadangan dan rencana, tanpa menetapkan nominal otomatis.
4. Self-report dasar atau knowledge check belum benar → materi investasi pemula. Pengakuan berpengalaman dengan jawaban salah menampilkan penjelasan, bukan hukuman.
5. Kondisi lain → jalur mengikuti tujuan utama; topik lanjut hanya ditawarkan jika pemahaman dasar terkonfirmasi.
6. `motivationStyle` mengatur penyajian: checklist / progress tenang / kartu eksplorasi / personal best. Kompetisi sosial membutuhkan consent terpisah.
7. `challengeIntensity` mengatur jumlah/frekuensi aktivitas, tidak menaikkan nominal menabung, frekuensi belanja, atau risiko investasi.
8. `riskComfort` hanya preferensi awal: hati-hati / ingin memahami / terbuka / unknown. Jangan menampilkan skor numerik atau label konservatif-moderat-agresif sebagai hasil sah dari kuesioner singkat ini.
9. Bila kelak produk membutuhkan klasifikasi investasi formal, buat asesmen terpisah dengan metodologi tervalidasi, kapasitas kerugian, kebutuhan likuiditas, dan review pihak berkualifikasi sebelum dirilis.

Tidak ada perubahan profil diam-diam berdasarkan satu pengeluaran. Review mingguan boleh mengusulkan penyesuaian tempo; pengguna menyetujui atau menolak. Simpan versi aturan dan alasan agar hasil bisa dijelaskan dan direproduksi.

### Skenario penerimaan personalisasi

| Masukan | Hasil yang diharapkan |
| --- | --- |
| Pemula, cadangan belum ada, tantangan intensif | Jalur fondasi; tantangan belajar boleh intensif, tidak ada dorongan investasi agresif |
| Paham investasi, tertunggak, nyaman risiko | Stabilisasi tetap prioritas; materi lanjut opsional, tanpa rekomendasi produk |
| Semua jawaban kondisi keuangan dilewati | Status tidak cukup data, konten umum, tidak mengklaim kesiapan |
| Suka tantangan tetapi risiko tidak nyaman | Personal best dan misi pendek; pengalaman risiko tetap hati-hati |
| Ubah gaya dari kompetitif ke santai | UI dan misi berikutnya berubah; histori, saldo, dan XP tidak berubah |

## 6. Struktur layar dan aktivitas utama

Pertahankan pola navigasi yang sudah ada agar perubahan tidak terlalu besar:

```text
Home
  Ringkasan uang: berdasarkan data yang dicatat
  Tujuan utama + progres
  Misi hari ini + lanjutkan belajar
  Tagihan mendatang / review mingguan
Transaksi
  Riwayat, cari/filter, detail, edit/hapus
  Dompet, kategori, transfer antar dompet
[+] Catat (aksi, bukan tab)
  Manual / teks cepat / scan struk
  Review hasil -> konfirmasi -> simpan
Progress
  Arus kas dan budget
  Tujuan dan milestone
  Level, badge, konsistensi, riwayat reward
Profil
  Personalisasi dan assessment ulang
  Preferensi notifikasi, privasi, ekspor/hapus data
  Akun dan keamanan
```

Tujuan, Misi, dan Belajar adalah subhalaman yang dapat dicapai dari Home/Progress, bukan menambah tab primer. Nonfinansial Career/Habit/Health/Knowledge disembunyikan dari jalur utama baru, tidak langsung dihapus dari database.

### Setup setelah signup

Konfirmasi hasil assessment → mata uang dan zona waktu → buat dompet → saldo awal opsional → rincian tujuan (target/tenggat opsional) → budget opsional → misi pertama.

Saldo awal bukan pemasukan. Tidak mengisi saldo harus tampil “belum diatur”, bukan nol yang dianggap data valid. Target dan tenggat yang tidak realistis cukup diberi penjelasan dan opsi revisi; jangan mengubahnya otomatis.

### Loop harian

Buka Home → pilih misi relevan → catat transaksi yang memang terjadi atau review “tidak ada transaksi” → konfirmasi → persistensi sukses → evaluasi misi → reward satu kali → lihat dampak dan langkah berikutnya.

- Pencatatan gagal tidak menampilkan saldo/reward final. Bila offline support belum ada, tampilkan error dan pertahankan form.
- Scan/AI parser hanya draft; pengguna wajib memeriksa nominal, tanggal, kategori dan item.
- Transfer antar dompet bukan pendapatan atau pengeluaran dan bukan sumber XP ganda.
- Edit/hapus transaksi merekonsiliasi saldo, laporan, misi, dan reward secara konsisten.

### Loop mingguan dan bulanan

Review ringkas → bandingkan dengan rencana milik sendiri → jelaskan keterbatasan data → pilih penyesuaian budget/tujuan/tempo → konfirmasi → misi periode berikutnya.

Bulan baru tidak menghapus histori. Reset budget/quest berdasarkan zona waktu akun. Perubahan zona waktu tidak boleh menggandakan reward.

### Tagihan sebagai boss battle

Tambah tagihan nyata → jadwalkan reminder opsional → catat pembayaran → pilih kaitkan transaksi yang sudah ada atau buat transaksi baru → konfirmasi status → reward sekali. Tombol “catat lunas” bukan pembayaran melalui bank. Keterlambatan memberi bantuan/replanning, bukan memotong saldo atau mengunci fitur.

## 7. Daftar fitur dan prioritas

Status “ada” berarti ditemukan kode/dokumentasi, belum diverifikasi runtime. P0 = fondasi MVP; P1 = setelah fondasi lolos acceptance; P2 = eksplorasi opsional. Inventaris ini tidak menyatakan semua fitur harus dibangun sekaligus.

| ID | Fitur | Status awal | Prioritas / keputusan | Acceptance minimum |
| --- | --- | --- | --- | --- |
| F01 | Welcome dan assessment sebelum signup | Belum ditemukan pada flow aktif | P0 baru | Hasil terlihat sebelum form signup; login lama tidak terhalang |
| F02 | Draft, back/edit/resume assessment | Baru | P0 | Restart mempertahankan jawaban; hapus draft bekerja |
| F03 | Profil personalisasi + penjelasan | Baru | P0 | Output deterministik, unknown eksplisit, dapat diubah |
| F04 | Signup/login/verifikasi/recovery | Auth dasar ada | P0 revisi | Verifikasi dibedakan dari gagal; reset password dan callback diuji |
| F05 | Setup dompet dan saldo awal | Dompet ada, setup personal baru | P0 integrasi | Saldo awal bukan pemasukan; lewati setup opsional aman |
| F06 | Transaksi manual, kategori, dompet, transfer | Kode terkait ada | P0 audit/perkuat | Saldo benar; transfer netral; edit/delete konsisten |
| F07 | Tujuan finansial dan milestone | Model terstruktur perlu dibangun/audit lanjutan | P0 | Target dapat diedit; progres memakai alokasi eksplisit, tidak dihitung ganda |
| F08 | Budget kategori/periode | Belum terkonfirmasi sebagai modul penuh | P0 | Periode jelas, transfer dikecualikan, perubahan budget bisa direview |
| F09 | Home personal | Dashboard ada | P0 revisi | Prioritas sesuai profil; tidak ada nominal/utang dummy |
| F10 | Misi finansial berbasis template | Quest/AI service ada | P0 revisi | Syarat dan reward jelas, fallback tanpa AI, claim idempoten |
| F11 | XP, level, badge, konsistensi | Ada beberapa komponen | P0 konsolidasi | Satu aturan reward, tidak memberi XP untuk nominal/risiko |
| F12 | Progress dan review berkala | Stats/chart ada | P0 revisi | Kosong/incomplete dibedakan dari nol; histori tetap ada |
| F13 | Privasi, edit profil, ekspor/hapus akun | Sebagian kode ada | P0 audit/lengkapi | Isolasi akun diuji; penghapusan dan ekspor tidak bocor ke akun lain |
| F14 | Reminder opt-in | Service tersedia | P0 integrasi | Izin ditolak tidak menghalangi aplikasi; waktu dan mute dapat diubah |
| F15 | Edukasi dasar sesuai literasi | Baru untuk jalur terstruktur | P0 konten minimum | Materi singkat + cek pemahaman; tidak memberi rekomendasi produk |
| F16 | Scan struk dan teks cepat | Parser/composer tersedia | P1 hardening | Konfirmasi pengguna, error recovery, uji duplikasi |
| F17 | Tagihan/boss battle | Provider berisi data contoh | P1 ganti dengan data nyata | Persistensi, pembayaran parsial/status jelas, tidak membuat transaksi ganda |
| F18 | Backup/import/restore | Service tersedia | P1 hardening | Validasi format, preview, deduplikasi, rollback kegagalan |
| F19 | Offline write dan sinkronisasi | Belum diverifikasi | P1 | Outbox, idempotency, konflik dan ownership diuji |
| F20 | Leaderboard opt-in | Ada dokumentasi/integrasi | P2 | Skor server, tanpa saldo/net worth publik, keluar kompetisi bekerja |
| F21 | AI coach | AI quest service tersedia | P2 | Consent data, fallback, tidak bisa mengubah uang/profil risiko/reward |
| F22 | Simulasi investasi | Baru | P2 | Uang virtual jelas, edukasi risiko, bukan eksekusi transaksi |
| F23 | Web3 wallet | Ada halaman/dokumentasi | P2 terpisah | Tidak wajib signup; tidak mengesankan verifikasi profil keuangan |
| F24 | Gacha | Prototype tersedia | Tidak masuk MVP | Jika dipertahankan: kosmetik gratis, tanpa uang nyata dan tanpa bonus XP acak |
| F25 | Kategori life RPG nonfinansial | Kode/model tersedia | Parkir dari UX utama | Data lama tidak dihapus dan migrasi dapat dipulihkan |

## 8. Aturan gamifikasi

- Progression mengukur aktivitas/konsistensi yang bermakna, bukan kekayaan. Financial rank bukan credit score atau ukuran kelayakan investasi.
- Reward untuk menyelesaikan review, belajar, dan milestone; bukan setiap transaksi tanpa batas. Pengguna tidak perlu belanja demi mempertahankan streak.
- Usulan streak = check-in bermakna, termasuk review tanpa transaksi. Sediakan jeda; kehilangan streak tidak menghapus level atau akses data.
- Semua award harus memiliki `eventId`/idempotency key unik, account scope, versi aturan, dan alasan. Satu aktivitas tidak boleh mendapat reward lagi dari refresh, retry atau restart.
- Batasi reward per jenis/periode melalui konfigurasi server. Nilai XP final perlu balancing terpisah sebelum implementasi; jangan menambah formula kedua di samping kode lama.
- Gunakan transaksi database/RPC untuk perubahan aktivitas dan ledger reward yang berkaitan. Klien tidak berwenang menetapkan total XP.
- Reversal menggunakan event kompensasi terhubung ke award awal; jangan menghapus histori ledger. Milestone dan saldo direkonsiliasi ketika sumber diubah.
- Jangan memotong uang, mengunci fitur inti, atau mempermalukan pengguna karena terlambat atau gagal target.
- Reward kosmetik tidak boleh mendorong belanja nyata. Reminder tidak menggunakan ancaman atau urgensi palsu.

## 9. Rencana arsitektur — belum dibuat

Gunakan Provider dan GoRouter yang sudah dipakai; jangan migrasi framework hanya untuk onboarding.

```text
lib/features/onboarding/
  models/assessment_answer.dart
  models/assessment_draft.dart
  pages/welcome_page.dart
  pages/assessment_page.dart
  pages/assessment_result_page.dart
  providers/onboarding_provider.dart
  services/assessment_draft_store.dart
lib/features/personalization/
  models/financial_personalization.dart
  services/personalization_engine.dart
  services/personalization_repository.dart
lib/features/setup/
  pages/financial_setup_page.dart
lib/features/goals/
  models/  pages/  providers/  services/
lib/features/budget/
  models/  pages/  providers/  services/
lib/features/learning/
  models/  pages/  services/
lib/features/gamification/
  services/reward_repository.dart
  models/reward_event.dart
```

### Data yang diusulkan

| Entitas | Field inti / batasan |
| --- | --- |
| LocalAssessmentDraft | draft_id, schema_version, answers, current_step, expires_at; tidak menyimpan kredensial |
| financial_personalizations | user_id unik, answers, derived_profile, reason_codes, rule_version, assessment_version, consent_version, completed_at, updated_at |
| onboarding_states | user_id unik, setup_step, completed_at, imported_draft_id; hindari status duplikat yang saling bertentangan |
| financial_goals | id, user_id, type, target_amount nullable, currency, target_date nullable, status |
| goal_allocations | id, user_id, goal_id, source_id, amount; alokasi bukan expense baru |
| budgets | id, user_id, category_id, period_start/end, amount, currency |
| quest_assignments | id, user_id, template_version, period_key, status, evidence_id |
| reward_events | id, user_id, source_event_id, rule_version, xp_delta, reason, reversal_of; unique dedup key |
| learning_progress | user_id, lesson_id, version, completed_at; retake bukan farming XP |

Gunakan tipe uang presisi, currency eksplisit, dan timestamp konsisten. Detail migration/DDL ditentukan setelah audit skema yang ada, bukan menyalin tabel ini begitu saja. Raw answers hanya milik pengguna dan akses layanan yang memang diperlukan. Semua tabel per-user membutuhkan RLS; data publik leaderboard harus proyeksi terpisah. Jangan meletakkan service-role key di Flutter.

Draft diimpor dengan upsert idempoten setelah session valid. Unknown bukan false, kosong bukan nol. Jangan mengirim raw answers, saldo, atau catatan transaksi ke analytics. Analytics cukup event tahap, versi flow, selesai/batal/error dan consent yang relevan.

## 10. Tahapan implementasi setelah blueprint disetujui

1. **Audit fondasi:** tetapkan brand, audience, skema transaksi/XP, ownership dan kebijakan data; uji baseline tanpa menyentuh perubahan lokal lain.
2. **Onboarding:** model, rule engine murni, unit test, draft, UI assessment, hasil sebelum signup.
3. **Auth dan setup:** typed registration outcome, guards, callback verifikasi/recovery, merge draft, RLS, existing-user migration.
4. **Keuangan inti:** dompet/transaksi, tujuan, budget, dashboard sesuai data dan empty state.
5. **Gamifikasi:** ledger reward server, template quest, konsistensi, level, edukasi dan review.
6. **Hardening/release:** privasi, penghapusan/ekspor, error/offline handling sesuai scope, aksesibilitas, integration test perangkat.
7. **P1/P2:** dikerjakan terpisah setelah evaluasi penggunaan nyata. Jangan membawa gacha, Web3 atau leaderboard ke critical path MVP.

### Gate pengujian sebelum release

- Unit: seluruh kombinasi rule prioritas, skip/unknown, jawaban kontradiktif, versi assessment, periode/zona waktu.
- Widget: back/edit/resume, layar kecil, text scaling, screen reader, CTA dan progress dinamis.
- Router: cold start, sesi kedaluwarsa, register langsung, callback email, setup belum selesai, legacy user, tanpa redirect loop.
- Auth/integrasi: signup verifikasi aktif/nonaktif, email sudah ada, resend, password recovery, draft gagal sync, verifikasi lintas perangkat.
- Keuangan: saldo awal, transfer, refund, edit/hapus, data kosong, pembagian alokasi tujuan; tidak ada double counting.
- Reward: double tap, retry setelah timeout, dua perangkat, crash sebelum response, koreksi aktivitas; award maksimal sekali.
- Security: akun A tidak bisa baca/tulis data B; klien tidak bisa memalsukan XP; analytics tidak berisi raw answers.
- Migrasi: akun lama tetap login dan saldo/XP/histori tidak hilang; rollback dan feature flag onboarding tersedia.
- Manual device: callback dan notifikasi di Android/iOS yang ditargetkan; tidak cukup hanya lulus widget test.

### Metrik evaluasi produk

Pantau penyelesaian assessment, drop-off per pertanyaan, signup setelah melihat hasil, aktivasi misi pertama, return untuk review, perubahan profil oleh pengguna, dan error sync. Jangan menjadikan frekuensi transaksi/belanja atau peningkatan risiko sebagai KPI keberhasilan. Target numerik baru ditetapkan setelah baseline; tidak mengklaim dampak tanpa pengukuran.

## 11. Keputusan untuk review sebelum coding

- Setujui fokus finance-first dan parkir kategori life RPG dari navigasi utama?
- Setujui pemisahan gaya motivasi, intensitas tantangan, literasi, dan risiko—bukan satu skor agresivitas?
- Setujui MVP pengelolaan uang dan edukasi, tanpa transaksi/rekomendasi produk investasi?
- Setujui onboarding singkat dengan jawaban sensitif opsional dan profil dapat diubah?
- Setujui P0 serta penundaan leaderboard, gacha dan Web3 dari jalur utama?

Dokumen ini adalah deliverable perencanaan. Belum ada route, tabel, UI, atau perilaku aplikasi yang diubah olehnya.
