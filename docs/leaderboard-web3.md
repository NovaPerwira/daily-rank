# Leaderboard dan Web3

## Aktivasi

1. Database harus sudah memakai schema `supabase/migrations.sql`.
2. Jalankan `supabase/migrations/202609120001_leaderboard.sql` sekali melalui Supabase SQL Editor. Migrasi mengisi leaderboard dari akun dan XP yang sudah ada, memasang trigger, RLS, dan publication Realtime. Tidak ada seed dummy.
3. Buat project di https://dashboard.reown.com, lalu isi `REOWN_PROJECT_ID` dan `WEB3_APP_URL` (URL HTTPS aplikasi) di `.env`. Project ID adalah identifier publik; jangan masukkan private key atau seed phrase.
4. Daftarkan origin aplikasi web di pengaturan project Reown. Jalankan `flutter pub get`, lalu build ulang aplikasi.
5. Akses Profile → Leaderboard / Privacy / Web3 Wallet.

## Perilaku

- Top 100 berdasarkan jumlah lima kolom XP di `user_stats`. Nilai sama berbagi peringkat; urutan di antara nilai sama memakai ID agar stabil.
- Database memperbarui proyeksi saat profil/XP berubah. Klien mengambil ulang top 100 pada event Realtime dan saat aplikasi kembali aktif. Status koneksi terlihat, dengan retry dan pull-to-refresh.
- Akun lama dan baru anonim secara default. Hanya `display_name`, `anonymous`, `total_xp`, dan ID leaderboard acak yang tersedia bagi pengguna lain yang login. ID akun, avatar, email, transaksi, dan wallet tidak dikirim. Pengaturan Privacy disimpan di profil milik sendiri.
- Anonim menyembunyikan nama; perubahan menjadi anonim tidak menghapus informasi yang sudah dilihat/disimpan orang lain sebelumnya.
- Skor memakai XP aplikasi yang tersimpan, bukan data contoh. Schema lama masih mengizinkan pemilik akun mengubah XP sendiri; leaderboard ini bukan sistem kompetisi dengan proteksi kecurangan. Hadiah bernilai memerlukan otorisasi perolehan XP di server terlebih dahulu.
- Wallet menggunakan Reown AppKit dan persetujuan WalletConnect, dengan pilihan jaringan, QR, alamat/account, dan disconnect pada account modal. Koneksi berakhir saat halaman wallet ditutup. Alamat tidak ditautkan sebagai bukti kepemilikan akun Supabase, dan tidak disimpan di leaderboard.
- Android/iOS mendaftarkan callback `kavushion://wallet`. Uji return-to-app pada perangkat nyata. Versi SDK dipilih oleh resolver agar kompatibel dengan dependency proyek; versi yang terpasang tercatat di `pubspec.lock`.

## Verifikasi integrasi (dua akun/perangkat)

1. Login akun A dan B, buka leaderboard keduanya; cocokkan XP dengan `user_stats`.
2. Ubah XP A melalui aktivitas aplikasi. Kedua layar harus diperbarui tanpa refresh manual. Uji pula saat peserta di luar top 100 naik ke top 100.
3. Pada A matikan anonim; B melihat username A. Aktifkan kembali; B melihat Anonim. Periksa payload `leaderboard_entries` tidak memiliki email/user_id/avatar.
4. Dengan JWT B, SELECT profil A harus tidak mengembalikan baris; UPDATE leaderboard harus ditolak. JWT anon tidak boleh SELECT leaderboard.
5. Putuskan jaringan, sambungkan kembali; pastikan status dan ranking pulih. Uji retry setelah backend tidak tersedia.
6. Koneksikan wallet dari QR/deep link, tolak lalu ulangi persetujuan, ganti network, disconnect, dan tutup/buka ulang halaman. Pastikan koneksi tidak diklaim berhasil sebelum wallet menyetujui.

Dokumentasi SDK: https://supabase.com/docs/reference/dart/stream dan https://docs.reown.com/appkit/flutter/core/usage.
