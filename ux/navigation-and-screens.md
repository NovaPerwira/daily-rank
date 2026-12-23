# Daily Rank — Navigation and screen specifications

Status: **Phase 5 DRAFT v0.1**. Specifies *what each screen must do and how it behaves*, not pixel design. It builds on the
existing app (Flutter, GoRouter, shared components in `lib/core/ui/`) and changes as little of its structure as the
requirements allow. Requirement ids (REQ-…) refer to `product/PRD.md`; operation names to `API/API_CONTRACT.md`.

Language: Indonesian first (all current UI strings are inline Indonesian); strings go through keys so English can be added.
Error text comes from `api.error.<CODE>`.

---

## 1. Principles

1. **Capture first.** The most frequent action (log money) is at most two taps from anywhere and needs only amount,
   account and category.
2. **Facts and estimates look different.** Recorded numbers use the solid style and the label "Tercatat". Anything derived
   from assumptions (freedom projection, forecasts, suggestions) uses the dashed style, the label "Perkiraan", and opens a
   sheet listing the assumptions and the data period behind it (REQ-FF-02, REQ-AI-02).
3. **Progressive disclosure.** Business, trading and investment screens do not exist in navigation until the user enables the
   module in Profil → Fitur lanjutan. Onboarding never mentions them (REQ-ONB-02).
4. **Unknown is not zero.** A missing balance, income or expense shows "Belum diisi" with an action, never `0` (REQ-ONB-01).
5. **Nothing ambiguous is recorded silently.** Imports, notification capture and AI suggestions land in the review queue
   (REQ-CAP-02, REQ-AI-01).
6. **No dark patterns.** Gamification celebrates logging, reviewing and saving; it never celebrates spending, trade count
   or profit size (REQ-GAM-01).

## 2. Navigation map

### 2.1 Bottom bar (phones) / navigation rail (≥ 840 dp wide: tablets, web, desktop)

**Revised 2026-11-01 (v5 navigation, see `ux/design-v2/README.md`):** four tabs and the centre Catat button. Profil is no longer a tab; it opens from the avatar at the top right of each tab page.

| Tab | Route | Contains |
|---|---|---|
| Hari ini | `/dashboard` | Overview (S-10) with the Tutup Hari card (`/close-day`, `/day-closed` are full-screen flows, no bar) |
| Catatan | `/cashflow` | Sub-navigation: Transaksi (`/cashflow`) · Perlu ditinjau (`/inbox`) · Rekening (`/accounts`) |
| Jalur | `/goals` | Existing sub-tabs: Freedom, Tabungan, Budget, Utang, Investasi (the Peta/Jalur map is not built yet) |
| Capaian | `/capaian` | Level, this week's closed days, active missions, links to Peringkat, Karakter, Statistik (`/stats`), Ringkasan minggu, Review bulanan, Belajar, Arena |
| (avatar) Profil | `/profile` | Accounts, income sources, import, capture, sync, modules, data export/deletion, privacy; lights no tab |

Centre button → quick add (S-12). Long-press (or the sheet's secondary buttons): Transfer, Scan struk, Impor.

### 2.2 Routes

| Route | Screen | State |
|---|---|---|
| `/welcome`, `/onboarding/*`, `/login`, `/register`, `/verify-email`, `/recover`, `/setup` | S-01…S-03 | exists |
| `/dashboard` | S-10 | exists, to rework |
| `/cashflow` | S-11 | exists, to rework |
| `/add-transaction`, `/add-income`, `/scan-receipt` | S-12, S-13 | exists, to rework |
| `/transactions/:id` | S-14 | **new** |
| `/accounts`, `/accounts/:id` | S-16, S-17 | **new** (today: device-only pockets in a sheet) |
| `/inbox`, `/catch-up/review` | S-18 | exists, to unify with capture |
| `/import` | S-19 | exists |
| `/auto-capture`, `/cloud-sync` | S-20, S-21 | exists (this project) |
| `/income-sources` | S-30 | **new** |
| `/goals` (tabs) | S-31…S-34 | exists, to rework |
| `/net-worth` | S-35 | **new** |
| `/weekly-summary` (weekly), `/review` (monthly review, exists) | S-36 | exists |
| `/settings/modules` | S-50 | **new** |
| `/business/*`, `/trading/*`, `/assets/*` | S-60… | **new, gated** |
| `/assistant` | S-90 | **new, gated** |

Deep links and notification taps keep using `PendingRoute`. Unauthenticated users reach only the public routes
(unchanged redirect rule). Back from a tab root goes to Beranda first (existing behaviour).

### 2.3 Platform capabilities (what to hide, not fake)

| Capability | Android | iOS | Web | Desktop |
|---|---|---|---|---|
| Manual entry, import files, review queue, reports | ✔ | ✔ | ✔ | ✔ |
| Receipt OCR (on device) | ✔ | ✔ | hidden | hidden |
| Notification capture | ✔ (opt-in) | not possible | hidden | hidden |
| Camera/gallery picker | ✔ | ✔ | file picker only | file picker only |
| Biometric lock (future) | ✔ | ✔ | — | — |

A hidden capability shows no dead button; Profil explains it once ("Tersedia di Android").

## 3. Cross-cutting behaviour

**Screen states** — every data screen defines all four:
- *Loading:* skeleton of the final layout (no spinner-only screens) after 300 ms.
- *Empty:* a sentence saying why it is empty plus the one action that fills it (see §6).
- *Error:* friendly text from the error code, a "Coba lagi" button when the code is retryable (`NETWORK`, `TIMEOUT`,
  `SERVER_ERROR`), otherwise the specific correction. Data already on screen is kept and marked stale, not blanked.
- *Offline:* reads show the last loaded data with "Terakhir diperbarui …". **Money writes need a connection in the MVP**
  (no offline write queue); the form is kept, the idempotency key is kept, and "Coba lagi" resends the same request.
  Notification capture is the exception: it works offline by design and syncs only if the user enabled it.

**Forms:** amount first with a numeric keypad; amount shown with thousands separators but stored as exact decimal; inline
validation using the client rules (same codes as the server); the primary button is disabled only while a request is
in flight, not for validation (validation messages explain instead); a double tap cannot send twice (key + disabled
while busy). Unsaved changes ask before leaving.

**Money display:** IDR without decimals when the amount is whole, two decimals otherwise; negatives in text ("−Rp 50.000")
and colour, never colour alone; liabilities show as "Utang Rp …".

**Feedback:** success snackbar with **Urungkan** for void-able actions; destructive actions (void, delete account data)
use a confirmation that names the consequence ("Transfer ini dan kedua sisinya akan dibatalkan").

**Accessibility (applies to every screen):**
- Targets ≥ 48 dp; focus order follows reading order; every control has a label; toggles and radio groups expose state.
- Text scales to 200 % without clipping (scrollable layouts, no fixed-height text).
- Contrast ≥ 4.5:1; status never relies on colour alone (icon + word).
- Live regions for status changes; progress and XP animations respect "reduce motion" and have a static fallback.
- Charts have a text summary and a data table view.
- Automated check per screen: Flutter `androidTapTargetGuideline` and `labeledTapTargetGuideline` (already used for the capture screen).

**Gamification placement:** XP and streaks appear only on Progres and as a small, dismissible toast after logging/review.
No full-screen celebrations during money entry. Nothing in Transaksi, Akun or Kebebasan is gamified.

## 4. Screen specifications

Format: **Purpose · Entry · Content · Actions · States · Data · Notes/acceptance**. `Status` = exists / rework / new.

### S-01…S-03 Welcome, assessment, sign-up, first setup — exists, rework S-03
- **S-03 First setup (`/setup`)** — Purpose: reach a truthful dashboard in under a minute. Steps (all skippable): goal →
  income profile → first account with opening balance and date → optional second account.
- Data: `accounts` insert (balance unknown allowed → account is created with an explicit "saldo awal belum diisi" flag shown
  on the account, opening balance stays 0 but displays "Belum diisi" until the user sets it).
- Acceptance: finishing with everything skipped still lands on Beranda with empty states; no module is mentioned.

### S-10 Beranda — rework (REQ-DASH-01)
- Content, top to bottom: net worth card (value, change vs. last month, link S-35; "Belum lengkap" if any account
  has no opening balance); month summary (pemasukan, pengeluaran, tingkat menabung — each with period and "Tercatat");
  review banner (count from S-18); next action (one only); recent transactions (5); goals strip; weekly review entry;
  module cards only for enabled modules.
- Rules: transfers never appear in pemasukan/pengeluaran; refunds reduce pengeluaran; savings rate shows "Belum cukup
  data" when income is zero.
- States: empty (no account) → "Tambah rekening pertama"; error keeps last values.
- Data: server-computed summary (Planned RPC; until then, client calculation per the data model with the same vectors).

### S-11 Transaksi — rework (REQ-TXN-04)
- Content: month selector, search, filter chips (akun, kategori, jenis, status, sumber impor), list grouped by date with
  daily net; each row: category icon, title, account, amount (sign + word), badges (Transfer, Refund, Impor, Otomatis,
  Dibatalkan).
- Actions: tap → S-14; swipe → batalkan (void) with undo; pull to refresh; paging 50 per page (keyset).
- Transfers show as one row "BCA → GoPay" (both legs merged) with neutral colour; voided rows hidden unless the filter
  "Tampilkan dibatalkan" is on.
- States: empty month, empty search result ("Tidak ada hasil untuk …"), error.

### S-12 Catat cepat (`/add-transaction`) — rework (REQ-TXN-01)
- Segments: Pengeluaran · Pemasukan · Transfer. Fields: amount, account (last used preselected), category (recent first),
  date (today), note (optional), for income: sumber penghasilan (optional, creatable inline).
- Behaviour: remembers last account/category; quick amount chips; save returns to the previous screen with a snackbar
  (Urungkan). "Simpan & tambah lagi".
- Errors: inline, from validation rules; server errors by code (e.g. `E_ACCOUNT_NOT_FOUND` → "Rekening tidak ditemukan,
  pilih ulang").
- Data: `create_transaction`; key generated when the user taps save and reused on retry.

### S-13 Transfer (segment of S-12) — rework (REQ-TXN-02)
- Fields: dari, ke (different), amount, date, note. If currencies differ: jumlah diterima, kurs, tanggal kurs, sumber kurs.
- Always visible helper: "Transfer tidak dihitung sebagai pemasukan atau pengeluaran."
- Cross-scope pairs (pribadi ↔ bisnis/trading) are disabled until those modules exist, with the reason shown.
- Data: `create_transfer`. Result row appears once in S-11.

### S-14 Detail transaksi — new
- Content: all fields, linked transactions (refund/reversal chain, other transfer leg, import source), revision history
  from `audit_logs` (changed fields only), reconciliation status.
- Actions: edit (revision-checked; transfer edits change both sides), refund (expense only) → S-15, batalkan, duplicate as new.
- States: voided (read-only, banner), stale (`E_STALE` → "Data berubah, muat ulang").

### S-15 Refund / reversal sheet — new (REQ-TXN-03)
- Shows original amount, already refunded, remaining; amount defaults to remaining; account defaults to original's.
- Errors: `E_REFUND_EXCEEDS_ORIGINAL` → show remaining. Result reduces net expense in the **refund's** month; label says so.

### S-16 Rekening — new (REQ-ACC-01)
- List grouped: Aset (kas, bank, e-wallet, tabungan, investasi) and Utang (kartu kredit, pinjaman); each with balance,
  "Belum diisi" when opening balance unknown, reconciliation chip (Cocok / Selisih / Belum dicek).
- Actions: add, reorder, archive. Type, scope and currency are read-only once used (`E_ACCOUNT_LOCKED` explained).
- Migration banner (one-time): "Rekening dari perangkat ini akan disimpan di akunmu" with preview before upload (idempotent).

### S-17 Detail rekening & rekonsiliasi — new
- Balance, recent activity, **Cocokkan saldo**: enter statement balance + date → shows computed vs. statement and the
  difference → "Buat penyesuaian" (adjustment, labelled, excluded from income/expense) or "Cari transaksi yang hilang".

### S-18 Antrean tinjauan — rework/unify (REQ-CAP-02, REQ-TXN-05)
- One queue for imported rows, captured notifications and AI categorization suggestions. Each item: normalized fields,
  reason in plain language (e.g. "Mungkin duplikat", "Transfer? tujuan belum jelas", "Format tidak dikenali"), source badge.
- Actions: terima, ubah lalu terima, tolak, "ini transfer" (pairs with the opposite leg), tautkan sebagai refund.
- Bulk: terima semua yang yakin (only items without a reason code). Nothing is accepted by timeout.
- Capture items show no raw notification text (only normalized fields), as designed.

### S-19 Impor — exists, rework (REQ-CAP-01/03/04)
- Steps: pilih sumber/format → pratinjau (counts, errors with row numbers and reason codes) → pertanyaan (date order,
  transfer destinations) → konfirmasi → ringkasan with **Urungkan impor**.
- Must state which formats are supported and say "Format belum didukung" instead of guessing. Re-importing the same file
  creates nothing new (shown as "0 baru, N sudah ada").

### S-20 Pencatatan otomatis (`/auto-capture`) and S-21 Sinkron cloud (`/cloud-sync`) — exist
- Unchanged by this plan except: S-20's "mapping sumber → rekening" row appears once rekening exist, and unmapped sources
  say so; S-18 is where captured items are reviewed.

### S-30 Sumber penghasilan — new (REQ-INC-01…03)
- List of sources with kind, last received, 12-month total (received only), share bar and concentration; add/edit; flag
  "berlanjut tanpa bekerja" (affects freedom, explained inline).
- Detail: monthly bars of received income; stability shown only with ≥ 6 months ("Belum cukup data" otherwise).
- Business-module users also see Diharapkan / Ditagih / Piutang / Diterima per source (module-gated).

### S-31 Tujuan (goals) — rework (REQ-GOAL-01)
- Goal with target, optional date, progress from **allocations** (not expenses). Allocating moves nothing between accounts;
  it earmarks. Over-allocation of an account's liquid balance is blocked with an explanation.

### S-32 Anggaran, S-33 Utang — rework
- Budget vs. actual uses net expense (refunds reduce it), excludes transfers; status = icon + word + colour.
- Utang is the liability accounts view (balance, interest, minimum payment); paying is a transfer; interest is an expense.

### S-34 Kebebasan finansial (`/goals` → tab "Freedom") — rework (REQ-FF-01…03)
- Top: "Perkiraan, bukan janji" banner.
- Inputs panel (editable, each with its source and period): basis pengeluaran (esensial/total), pengeluaran bulanan,
  penghasilan pasif, tingkat penarikan, imbal hasil, inflasi, kontribusi bulanan, aset yang dihitung.
- Output: target (FI number), progress bar (fact), three scenarios (konservatif / dasar / optimistis) as ranges with the
  assumptions beside each; "Belum tercapai dalam 50 tahun" when applicable; data coverage ("berdasarkan 5 bulan").
- Never a single date. Saving assumptions stores `formula_version`.

### S-35 Kekayaan bersih — new
- Assets and liabilities by account/asset with "unvalued" flags; memo lines (piutang, modal bisnis) excluded by default with
  a toggle; trend from monthly snapshots; "Tercatat" vs. valuation-based parts distinguished.

### S-36 Tinjauan mingguan — exists, rework
- Two minutes: facts (income/expense/saving this week vs. last), review queue count, 1–3 suggested actions, optional
  reflection. Facts and suggestions are visibly separate. Awards habit XP once per week (server).

### S-50 Fitur lanjutan (`/settings/modules`) — new (REQ-ONB-02)
- Toggles: Bisnis & freelance, Trading, Investasi & aset, Asisten AI. Each has a one-paragraph description and what data
  it adds; enabling adds navigation entries only; disabling hides them and keeps the data.
- Also in Profil: ekspor data, hapus akun (type-to-confirm, explains backups and timing), privasi, bahasa.

### S-60 Bisnis & freelance — new, gated (REQ-BIZ)
- Klien, proyek, faktur (status derived: draf/terkirim/sebagian/lunas/terlambat), pembayaran (cannot exceed invoice),
  piutang, arus kas dan laba bisnis (cash basis), kontribusi/penarikan pemilik with purpose and capital/distribution split.
- Always labelled: "Pendapatan bisnis bukan penghasilan pribadi sampai ditarik."

### S-70 Trading — new, gated (REQ-TRD)
- Akun trading (deposit/withdraw = boundary transfers with the profit/capital split preview), jurnal (entries, exits, fees,
  strategy tags, notes), metrik with "berdasarkan N dari M transaksi" and a list of incomplete trades with missing fields.
- Realized and unrealized P&L always in separate rows; unrealized labelled "Belum terealisasi".
- No gamification tied to P&L, trade count or leverage.

### S-80 Investasi & aset — new, gated (REQ-AST)
- Holdings/assets with cost basis, latest valuation (date + source), unrealized gain (labelled), allocation chart with a
  table alternative. "Tambah penilaian" (valuation) never creates cash; sale records proceeds to an account.

### S-90 Asisten — new, gated (REQ-AI)
- Chat-style with period chips; each answer shows "Dasar jawaban: periode, metrik" and fact/estimate marks; proposals
  (recategorise, create record) appear as cards with **Terapkan** / **Tolak**; nothing is applied without a tap.
- States: quota reached (shows reset time), data too thin ("Saya perlu lebih banyak data untuk …"), error.

## 5. Key flows

1. **First run:** S-01 → S-02 → S-03 → S-10 (empty states) → centre button → S-12 → saved → S-10 updates.
2. **Move money:** centre button (long-press) → S-13 → saved; S-11 shows one row; balances in S-16 change; S-10 totals do not.
3. **Import:** S-19 → preview → questions → confirm → S-18 for leftovers → S-10 badge clears. Undo from the summary.
4. **Capture:** S-20 enable (consent + OS access) → notification arrives → S-18 item → accept → appears in S-11 with "Otomatis/Impor" badge.
5. **Refund:** S-14 of an expense → S-15 → S-11 shows the refund linked; month expense drops.
6. **Reconcile:** S-17 → statement balance → difference → adjustment or find missing items.
7. **Freedom check:** Tujuan → Freedom → review inputs → scenarios → save assumptions.
8. **Enable a module:** Profil → Fitur lanjutan → toggle → new entry appears with a short first-use explainer.
9. **Leave:** Profil → ekspor data → file; Profil → hapus akun → confirm → signed out.

## 6. Empty-state catalogue

| Where | Message | Action |
|---|---|---|
| Beranda, no account | "Mulai dengan satu rekening. Cukup nama dan saldo awal, bisa dikosongkan." | Tambah rekening |
| Transaksi, empty month | "Belum ada catatan bulan ini." | Catat sekarang |
| Antrean tinjauan | "Tidak ada yang perlu ditinjau." | — |
| Sumber penghasilan | "Tambahkan sumber penghasilan agar terlihat dari mana uangmu datang." | Tambah sumber |
| Kebebasan, not enough data | "Perlu minimal 3 bulan pengeluaran, atau isi perkiraan sendiri." | Isi manual |
| Anggaran | "Buat anggaran untuk satu kategori dulu." | Buat anggaran |
| Trading, no trades | "Catat trade pertamamu. Metrik muncul setelah ada catatan yang lengkap." | Tambah trade |

## 7. Responsive behaviour

- **< 600 dp:** single column, bottom bar.
- **600–839 dp:** single column, wider cards, two-column summaries.
- **≥ 840 dp:** navigation rail; S-11 and S-18 use list + detail panes; forms become dialogs/side sheets; keyboard:
  `N` new transaction, `/` search, `Esc` close.
- Charts keep the same text summary at every size; tables replace charts when the width allows.

## 8. Reuse and change inventory

Reuse as is: `AppCard`, `PrimaryButton`, `TonalButton`, `AppSwitch`, `AppTopBar`, `SheetHandle`, `IconBadge`, snackbars, GoRouter
shell, `PendingRoute`, the import engine and inbox UI, the capture and cloud-sync screens.
Replace: client-side net worth / freedom / summary calculations (move to server functions with shared vectors), the
note-prefix wallet link, the `'Transfer'`-category pairing in the UI (after backfill), the random/gacha elements on the
core path.

## 9. Acceptance for a screen to be called done

Spec states implemented (loading/empty/error/offline) · accessibility guidelines test passes · text-scale 200 % check ·
validation messages mapped to codes · uses server figures or shared-vector calculations · widget tests for the states ·
no raw amounts/notes in logs · registered in `FEATURE_STATUS.md`.
