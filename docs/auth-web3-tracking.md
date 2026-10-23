# Login Google / Web3 Wallet & Pelacakan On-chain Otomatis

## Alur

```mermaid
flowchart TD
    R[Hasil assessment] --> S[Buat akun]
    S --> G[Lanjut dengan Google]
    S --> W[Lanjut dengan Web3 Wallet]
    S --> E[Email + password]
    G -->|OAuth, kembali via kavushion://login-callback| A[Sesi Supabase]
    W --> W1[1. Pilih wallet - Reown AppKit]
    W1 --> W2[2. Tanda tangani pesan SIWE - gratis, tanpa gas]
    W2 --> W3[3. supabase.auth.signInWithWeb3 memverifikasi tanda tangan]
    W3 --> A
    E --> A
    A --> P[Profil dibuat + flag finance_onboarding] --> SETUP[/setup/]
    W3 -.akun wallet.-> T[Web3TrackingController]
    T -->|saat login & app kembali aktif, maks. 5 menit sekali| F[Edge Function web3-sync]
    CRON[pg_cron tiap 15 menit] --> F
    F -->|Etherscan V2 + harga IDR| I[ingest_web3_activity]
    I --> TX[(transactions, dompet Web3 Wallet)]
    I --> ACT[(web3_activity)]
```

Opsi Google & Wallet ada di halaman **Register** dan **Login**. Akun baru dari Google/Wallet
mendapat profil + flag `finance_onboarding`, jadi mengikuti setup yang sama dengan akun email.

## Kode

| Bagian | File |
| --- | --- |
| Tombol Google / Wallet | `lib/features/auth/widgets/auth_method_buttons.dart` |
| Sheet login wallet (3 langkah) | `lib/features/auth/widgets/wallet_sign_in_sheet.dart` |
| Reown connect + `personal_sign` | `lib/features/auth/web3/wallet_connector.dart` |
| Pesan SIWE (EIP-4361) | `lib/features/auth/web3/siwe_message.dart` |
| `signInWithGoogle`, `signInWithWallet` | `lib/features/auth/providers/auth_provider.dart` |
| Sinkron otomatis + data aktivitas | `lib/features/web3/web3_tracking.dart` |
| Halaman Web3 Wallet (Profile → Web3 Wallet) | `lib/features/web3/pages/web3_wallet_page.dart` |
| Tabel + fungsi ingest | `supabase/migrations/202610080001_web3_tracking.sql` |
| Edge Function | `supabase/functions/web3-sync/` (`logic.ts` murni, `index.ts` I/O) |
| Test | `test/web3_auth_test.dart`, `test/web3_tracking_test.dart`, `test/web3_sync_logic_test.ts`, `test/web3_database_test.mjs` |

## Aktivasi (sekali)

### 1. Google
1. Google Cloud Console → OAuth client **Web application**. Authorized redirect URI:
   `https://<PROJECT_REF>.supabase.co/auth/v1/callback`.
2. Supabase → Authentication → Sign In / Providers → **Google**: aktifkan, isi Client ID & Secret.
3. Supabase → Authentication → URL Configuration → **Redirect URLs**: tambahkan `kavushion://login-callback`
   (Android/iOS). Untuk web, origin aplikasi web juga harus terdaftar.

### 2. Web3 Wallet
1. Supabase → Authentication → Sign In / Providers → **Web3 Wallet** → aktifkan **Ethereum**.
2. `.env`: `REOWN_PROJECT_ID` dan `WEB3_APP_URL` (HTTPS) — sudah dipakai sebelumnya.
3. Tambahkan `WEB3_APP_URL` ke **Redirect URLs** Supabase. Supabase menolak pesan SIWE yang `URI`-nya tidak terdaftar.
4. Disarankan aktifkan rate limit / CAPTCHA untuk endpoint Web3 di Supabase.

### 3. Database
Jalankan `supabase/migrations/202610080001_web3_tracking.sql` (setelah `202610060001_finance_p0.sql`) di staging dulu.

### 4. Edge Function
```bash
supabase functions deploy web3-sync
supabase secrets set ETHERSCAN_API_KEY=...            # wajib, https://etherscan.io/apidashboard (V2, satu key semua chain)
supabase secrets set WEB3_SYNC_CRON_SECRET=$(openssl rand -hex 32)
supabase secrets set COINGECKO_API_KEY=...            # opsional (demo key), mengurangi rate limit
supabase secrets set WEB3_CHAINS=1,137,42161,8453,10,56   # opsional; default semua
```
Key hanya ada di server — tidak pernah masuk ke APK / `.env` aplikasi.

### 5. Sinkron saat aplikasi tertutup (pg_cron)
Aktifkan extension `pg_cron` dan `pg_net`, simpan secret di Vault, lalu:
```sql
select vault.create_secret('<WEB3_SYNC_CRON_SECRET>', 'web3_sync_cron_secret');
select vault.create_secret('<ANON_KEY>', 'web3_sync_anon_key');

select cron.schedule('web3-sync', '*/15 * * * *', $$
  select net.http_post(
    url := 'https://<PROJECT_REF>.supabase.co/functions/v1/web3-sync',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || (select decrypted_secret from vault.decrypted_secrets where name = 'web3_sync_anon_key'),
      'x-cron-secret', (select decrypted_secret from vault.decrypted_secrets where name = 'web3_sync_cron_secret')
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 60000
  );
$$);
```
Tiap run menyinkronkan 20 wallet paling lama belum disinkron.

## Aturan pelacakan

- **Hanya alamat yang diverifikasi Supabase Auth** (identity `web3` hasil SIWE) yang dilacak. Klien tidak bisa
  mendaftarkan alamat sendiri: tabel `web3_wallets` hanya ditulis oleh Edge Function.
- Riwayat awal: **30 hari** terakhir, lalu inkremental per blok (cursor per chain).
- Jaringan: Ethereum, Polygon, Arbitrum, Base, Optimism, BNB Chain.
- Yang dicatat per transaksi (dikelompokkan per tx hash):

  | On-chain | Transaksi aplikasi |
  | --- | --- |
  | Terima koin native / stablecoin | `income` · Kripto Masuk (`income_type = side`) |
  | Kirim | `expense` · Kripto Keluar |
  | Swap (ada keluar & masuk di hash yang sama) | satu transaksi **selisih bersih** · Swap Kripto |
  | Biaya gas (hanya jika wallet ini pengirim, termasuk tx gagal) | `expense` · Biaya Gas |

- Nilai Rupiah: koin native dari CoinGecko (harga terdekat dengan waktu transaksi), stablecoin 1 USD × kurs
  USD/IDR. Jika harga tidak tersedia, chain itu **tidak** dimajukan dan dicoba lagi nanti — tidak pernah
  mencatat nominal tebakan.
- Stablecoin dikenali **berdasarkan alamat kontrak**, bukan simbol (token scam sering memakai nama "USDT").
  Token lain (NFT, memecoin, dll.) tidak dicatat karena nilainya tidak bisa dihargai dengan andal.
- Tanggal transaksi mengikuti zona waktu di setup (`finance_plans.data.timezone`, default Asia/Jakarta).
- Semua transaksi berlabel `[[wallet:web3]]` → masuk dompet **Web3 Wallet 💎** yang dibuat otomatis.
- Transaksi yang dihapus pengguna **tidak** dibuat ulang (hash tetap tercatat di `web3_activity`).
- Pengguna bisa menjeda/melanjutkan pelacakan di halaman Web3 Wallet.
- Ingest atomik per wallet: aktivitas, transaksi, dan cursor tersimpan bersamaan.

## Batasan yang diketahui

- Pelacakan khusus akun yang **login dengan wallet**. Akun email/Google belum bisa menautkan wallet.
- Swap ke/dari token yang tidak dikenali tercatat hanya sisi yang dikenali (mis. ETH keluar = Kripto Keluar).
- Biaya L1 data fee di L2 (Base/Optimism/Arbitrum) tidak dihitung, hanya `gasUsed × gasPrice`.
- Paket gratis Etherscan V2 mungkin tidak mencakup semua chain. Chain yang menolak tercatat di
  `web3_wallets.last_error` dan chain lain tetap jalan; hapus dari `WEB3_CHAINS` bila perlu.
- Kirim ke exchange/dompet sendiri yang lain tercatat sebagai Kripto Keluar (pengguna bisa ubah kategori).

## Verifikasi di perangkat

1. Register → Lanjut dengan Google → consent → kembali ke app → `/setup`. Ulangi dari halaman Login.
2. Register → Lanjut dengan Web3 Wallet → pilih wallet → setujui koneksi → kembali → Tanda tangani → setujui
   di wallet → `/setup`. Tolak tanda tangan sekali: harus muncul pesan "ditolak", tidak login.
3. Pada akun wallet: Profile → Web3 Wallet menampilkan alamat, "Menyinkronkan…", lalu daftar aktivitas.
   Kirim sejumlah kecil token testnet/mainnet ke alamat itu; dalam ≤5 menit setelah membuka app (atau ≤15
   menit via cron) transaksi muncul di tab Transactions tanpa input.
4. Tarik untuk refresh di halaman Web3 Wallet → sinkron paksa. Jalankan dua kali: tidak ada duplikat.
5. Jeda pelacakan → cron melewati wallet itu. Lanjutkan → sinkron langsung.
6. Login akun lain: tidak melihat wallet/aktivitas akun pertama.

Jalankan test lokal:
```bash
flutter test test/web3_auth_test.dart test/web3_tracking_test.dart
node --test test/web3_sync_logic_test.ts      # Node >= 23.6
node test/web3_database_test.mjs
```
