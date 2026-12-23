# Social API (Liga, Teman streak, Rujukan, Komunitas)

Status: **DRAFT v0.1 (2026-11-02)**. Migrasi `20261102000000_social.sql`, `20261103000000_social_ops.sql` (operasional) dan `20261104000000_social_fixes.sql` (perbaikan hasil audit), rollback keduanya di `supabase/rollbacks/`,
tes `social.test.mjs` (31) dan `social_ops.test.mjs` (10) dan `social_fixes.test.mjs` (10), lulus di Postgres sementara PGlite).
**Belum diterapkan ke proyek Supabase mana pun, jadi belum pernah dijalankan terhadap server sungguhan.** Klien Dart: `lib/core/api/social_api.dart` + `supabase_social_api.dart`; layar: `lib/feature/social/social_screens.dart` (Liga, Teman streak + Ajak teman, Komunitas = grup tertutup). Tes Dart: `test/social/social_test.dart` (17). Desain: `blueprint/10-alasan-masuk-dan-gamifikasi.md` §3.7 dan §3.8.

## Prinsip

- Semua opt-in. Bawaan: liga mati, teman mati. Mode tenang di aplikasi tetap menyembunyikan semuanya.
- **Tabel tertutup.** Klien tidak bisa `select` tabel mana pun; semua lewat fungsi di bawah (`rpc`). Tidak ada fungsi yang mengembalikan `user_id`, username, atau jumlah uang.
- Yang terlihat orang lain: alias (atau `Anonim XXXX`), XP minggu ini, posisi, status "tutup hari" teman, teks yang kamu posting.
- Semua angka batas (30 orang per liga, naik 5 / turun 3, 50 teman, 20 posting per hari) adalah **asumsi**, belum diukur.

## Kesalahan

Semua kesalahan memakai `errcode = 23514` dan kode di `detail`. Di PostgREST kode itu muncul di `details`.

| Kode | Arti |
|---|---|
| `E_AUTH` | Belum masuk |
| `E_ALIAS_INVALID` | Alias harus 3 sampai 20 huruf, angka, spasi, `. _ -` |
| `E_LEAGUE_OFF` / `E_FRIENDS_OFF` | Nyalakan dulu di pengaturan |
| `E_FRIEND_CODE` | Kode tidak dikenal, kode sendiri, atau pemiliknya mematikan fitur teman (satu jawaban untuk ketiganya) |
| `E_FRIEND_LIMIT`, `E_FRIEND_NOT_FOUND` | Batas 50 teman atau 20 permintaan terbuka; permintaan tidak ada |
| `E_REFERRAL_CODE`, `E_REFERRAL_USED`, `E_REFERRAL_NOT_NEW`, `E_REFERRAL_LIMIT` | Kode salah; sudah pernah memakai; akun sudah 3 hari tertutup atau lebih; kode sudah dipakai 50 kali |
| `E_GROUP_INVALID`, `E_GROUP_LIMIT`, `E_GROUP_FULL`, `E_GROUP_NOT_FOUND`, `E_OWNER_CANNOT_LEAVE` | Grup |
| `E_NOT_MEMBER`, `E_POST_INVALID`, `E_NO_LINKS`, `E_RATE_LIMIT`, `E_POST_NOT_FOUND` | Posting |
| `E_TEMPLATE_INVALID`, `E_TEMPLATE_LIMIT`, `E_TEMPLATE_NOT_FOUND` | Template |
| `E_DATE_INVALID` | `p_today` lebih dari satu hari dari tanggal UTC server |
| `E_WEEK_INVALID`, `E_WEEK_OPEN` | Hanya untuk penutupan minggu (service role) |

## Fungsi (semua `rpc`, hanya untuk pengguna masuk)

| Fungsi | Mengembalikan | Catatan |
|---|---|---|
| `social_get()` | baris pengaturan | Membuat baris bila belum ada. `invite_code` dipakai untuk teman dan rujukan |
| `social_set(p_league, p_friends, p_alias = null)` | baris pengaturan | `p_alias` null = tetap, `''` = hapus. Mematikan liga = keluar dari liga minggu ini |
| `league_join()` | `uuid` liga | Sekali per minggu. Tier mengikuti hasil minggu lalu (naik, turun, tetap) |
| `league_board()` | `pos, display_name, week_xp, is_me, zone` | `zone`: `up`, `down`, `stay`. Kosong bila belum bergabung. **XP liga hanya XP kebiasaan harian**: kunci hadiah yang memuat tanggal lengkap (`daily:2026-11-02:checkin`, `save:…`, `inbox:…`). Hadiah sekali-jalan (`goal:<id>`, `plan:setup`, pencapaian) tidak dihitung |
| `league_leave()` | | Mematikan liga dan keluar dari liga minggu ini |
| `friend_request(p_code)` | `uuid` | Bila lawan sudah meminta, langsung aktif |
| `friend_respond(p_id, p_accept)` | | Hanya penerima. Menolak = menghapus |
| `friend_remove(p_id)` | | Salah satu pihak |
| `friends_overview(p_today)` | `friendship_id, friend_status, incoming, display_name, closed_today, week_closed, streak_together` | Tiga kolom terakhir `null` kecuali pertemanan aktif dan kedua pihak menyalakan teman |
| `referral_redeem(p_code)` | `boolean` | Hanya mencatat siapa mengundang siapa |
| `referral_summary()` | `redeemed, activated` | `activated` = yang diundang sudah menutup minimal satu hari |
| `community_create_group(p_name, p_description)` | `uuid` | Maksimal 3 grup milik sendiri. Grup **tertutup**: kode gabung dibuat otomatis |
| `community_join_code(p_code)` | `uuid` grup | Satu-satunya cara masuk. Maksimal 30 anggota per grup, 20 grup per orang. Bergabung = setuju anggota lain melihat status tutup hari |
| `community_leave(p_group)`, `community_delete_group(p_group)` | | Pemilik tidak bisa keluar, ia menghapus grup |
| `community_groups_list(p_limit, p_today)` | `group_id, name, description, join_code, member_count, closed_today, is_owner` | Hanya grup yang saya ikuti |
| `community_members_today(p_group, p_today)` | `display_name, closed_today, week_closed, is_me` | Hanya anggota. Satu-satunya hal tentang anggota yang terlihat |
| `community_post(p_group, p_kind, p_body, p_parent)` | `uuid` | `p_kind`: `question`, `answer`, `story`. Jawaban wajib punya `p_parent` (pertanyaan di grup yang sama). Tanpa tautan, 20 per hari |
| `community_feed(p_group, p_limit, p_before)` | `post_id, parent_id, kind, body, display_name, posted_at, is_mine` | Hanya anggota. Posting tersembunyi tidak muncul |
| `community_report(p_post, p_reason)` | | Tiga pelapor berbeda menyembunyikan posting |
| `community_delete_post(p_post)` | | Penulis |
| `template_publish(p_title, p_description, p_payload)` | `uuid` | `p_payload`: `{"categories":[{"name":"Makan","percent":30}]}`. Hanya persentase, total paling banyak 100, 1 sampai 20 baris, tanpa kunci lain |
| `template_list(p_limit, p_before)` | `template_id, title, description, payload, display_name, uses_count, posted_at, is_mine, official` | Template resmi (`official`, nama "Daily Rank") tampil duluan |
| `community_challenge(p_group, p_today)` | `target, days_all_closed, days_so_far` | Tantangan minggu ini: hari di mana SEMUA anggota menutup hari (target 5). Hanya kemajuan, tidak memberi XP. Hanya anggota |
| `faq_list(p_category, p_query)` | `faq_id, category, question, answer` | Tanya jawab terkurasi tim (bukan forum). Kategori: `dana_darurat`, `utang`, `privasi`, `umum`. Hanya entri terbit |
| `template_use(p_id)` | `jsonb` payload | Menghitung pemakaian sekali per orang |
| `template_delete(p_id)` | | Penulis |

## Tugas terjadwal (service role)

Migrasi operasional menjadwalkan `league_settle` lewat **pg_cron** (job `daily-rank-league-settle`, Minggu 17:05 UTC = Senin 00:05 WIB) bila ekstensi tersedia; bila tidak, ia hanya memberi notice dan fungsinya dipanggil manual. Aktifkan pg_cron di proyek sebelum migrasi ini diterapkan.

`league_settle(p_week date)`: menutup minggu yang sudah lewat (Senin, zona Asia/Jakarta): menetapkan peringkat akhir dan hasil `up` / `down` / `stay`.
Jalankan sekali tiap Senin dini hari untuk minggu sebelumnya. Aman dijalankan ulang. Belum ada penjadwalnya (pg_cron atau Edge Function terjadwal).

Aturan: naik = 5 teratas dengan XP minggu itu lebih dari 0, hanya di liga berisi minimal 10 orang. Turun = 3 terbawah, hanya di liga berisi minimal 15 orang.

## Tanggal "hari ini"

`p_today` (opsional) adalah tanggal kalender di perangkat orang itu, dikirim klien sebagai `yyyy-MM-dd`. Server memakainya untuk "sudah tutup hari ini" dan minggu berjalan, supaya orang di luar WIB tidak melihat hari Jakarta. Harus dalam rentang satu hari dari tanggal UTC server (semua zona waktu nyata masuk), kalau tidak `E_DATE_INVALID`. Tanpa `p_today`, server memakai Asia/Jakarta. **Minggu liga tetap memakai waktu Jakarta**: satu liga berbagi satu jam.

**Streak bersama** menghitung hari berturut-turut saat KEDUA orang menutup hari, tanpa pembeku (streak pribadi punya satu pembeku per bulan). Layar menuliskannya apa adanya.

## Fungsi tim (service role, tidak pernah dipanggil dari aplikasi)

| Fungsi | Gunanya |
|---|---|
| `admin_publish_official_template(title, description, payload)` | Menerbitkan template resmi |
| `admin_hide_post(post, hidden)` / `admin_hide_template(id, hidden)` | Menyembunyikan atau memulihkan |
| `admin_open_reports(limit)` | Posting yang dilaporkan, terbanyak dulu |

Entri Tanya jawab diubah langsung di tabel `faq_entries` oleh tim.

## Yang sengaja belum ada

- **Hadiah rujukan.** Blueprint 04 menyebut 7 hari Premium. Itu keputusan penagihan dan menyangkut `membership_entitlements`, jadi tidak diberikan di sini. Yang tercatat hanya siapa mengundang siapa.
- **Tantangan bersama teman** (Q-05, dua orang): hanya streak bersama dan status hari ini. Tantangan grup ada (`community_challenge`).
- **Antarmuka moderasi.** Fungsi tim ada, tapi belum ada layar atau dasbor admin.
- **Layar** untuk Template, Tanya jawab, dan kemajuan tantangan grup: backend siap, klien Dart dan layarnya belum.
- **Pembersihan data lama** (liga berumur setahun lebih, laporan lama): belum ada.
- **Notifikasi** (teman menutup hari, naik liga) dan **penghapusan otomatis** posting lama.
- **Liga mati otomatis untuk pengguna dengan tunggakan** (blueprint 10 §6): belum.
- Pencocokan liga berdasarkan persona atau tahap kebebasan: liga saat ini hanya berdasarkan tier hasil minggu lalu.
