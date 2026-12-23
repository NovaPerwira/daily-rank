# Scale and reliability — from one user to thousands

Status: **DRAFT v0.1 (2026-11-01)**. Extends `architecture.md` (target architecture) with a capacity model, the defects found
when reading the code for "thousands of users", what was fixed, and what is still open.

Evidence labels used everywhere in this file:

- **[Verified]**: read in the repository or proven by a test that ran (command given).
- **[Assumption]**: a number I chose to reason with. Not measured. Replace it with real data as soon as there is any.
- **[Unmeasured]**: expected effect, no benchmark was run. Do not quote as a result.

Ringkasan (Bahasa Indonesia): fondasi Anda (RLS, RPC idempoten, perhitungan di server) sudah cocok untuk ribuan pengguna.
Yang akan menyakitkan bukan basis datanya, melainkan **pola akses**: klien memuat semua transaksi lalu menghitung sendiri,
leaderboard memakai Realtime sehingga biaya naik kuadratik terhadap jumlah pengguna, dan ada satu fungsi `SECURITY DEFINER`
yang mempercayai `user_id` dari pemanggil. Tiga hal itu (plus indeks dan RLS) sudah diperbaiki di migrasi
`20261016000000_scale_hardening.sql`. Yang belum: Beranda/Transaksi masih memuat semua baris (butuh backfill M3 dan keputusan UI).

---

## 1. What "thousands of users" means here

| Quantity | Value | Label |
|---|---|---|
| Monthly active users (MAU) | 5,000 (design target); stress case 50,000 | [Assumption] |
| DAU / MAU | 30% → 1,500 DAU | [Assumption] |
| App opens per DAU per day | 3 | [Assumption] |
| Transactions recorded per active user per month | 40 | [Assumption] |
| Peak-to-average request ratio (evening) | 10× | [Assumption] |

Derived (arithmetic on the assumptions above):

| Derived | Calculation | Result |
|---|---|---|
| New transaction rows / month | 5,000 × 40 | ≈ 200,000 |
| Rows after 3 years (flat MAU) | 200,000 × 36 | ≈ 7.2 million |
| Table + index size after 3 years | 7.2 M × ~0.6 KB (heap + 4 indexes) | ≈ 4–5 GB [Assumption on row width] |
| App opens / day | 1,500 × 3 | 4,500 |
| Average API requests / second | 4,500 opens × ~10 requests ÷ 86,400 s | ≈ 0.5 req/s; peak ≈ 5 req/s |

Conclusion: **for a few thousand users the database itself is not the constraint.** A single Postgres instance serves
thousands of indexed requests per second. The risks are the access patterns in §2.

## 2. Findings (read from the code, ranked)

### F-1  The client loads every transaction and computes everything itself — [Verified], OPEN
`UserStatsService.fetchTransactions` pages 1,000 rows at a time up to `transactionLimit = 20000`
(`lib/core/services/user_stats_service.dart:15–20,115`), and `DashboardScreen._load` calls it on every open. The dashboard
then sums months and balances on the device (`monthSummary`, `cashPosition`).

Cost for one open, at ~0.5 KB of JSON per row [Assumption]:

| User history | Rows | Transfer per open | Per 4,500 opens/day |
|---|---|---|---|
| 6 months | 240 | ~120 KB | ~0.5 GB |
| 24 months | 960 | ~480 KB | ~2.2 GB |
| Hit the cap | 20,000 | ~10 MB | far beyond a phone's patience |

It also parses all rows on the UI isolate, so a heavy user gets jank before the server gets slow. This grows with
**history × opens**, not with users, so it is worst for exactly the loyal users you want.

Fix path (server side **done**, client wiring **open**): `monthly_cashflow(p_month)` returns the month in one indexed
query (~0.5 KB). Balances already come from the `account_balances` view. Lists use keyset pages
(`LedgerApi.listTransactions`, 50 rows). Wiring it into Beranda/Transaksi touches files that are mid-redesign in your working
tree, so it was not done; see §5, O-1.

### F-2  Leaderboard Realtime fan-out — [Verified], FIXED
`LeaderboardScreen` subscribed to *all* changes of `leaderboard_entries` and re-queried the top 100 after every event, from
every open client. `leaderboard_entries` was also in the `supabase_realtime` publication, and a trigger rewrote a row on every
`user_stats` update. Work per second = viewers × events, and both grow with users, so cost grows **quadratically**.

Illustration [Assumption: V = viewers on the screen, E = XP events per second across all users]:

| Scale | V | E | Top-100 queries/s before | After (60 s cache, shared in-flight) |
|---|---|---|---|---|
| 5,000 MAU | 50 | 1 | 50 | ≈ 0.8 |
| 50,000 MAU | 500 | 10 | 5,000 | ≈ 8 |

Fix: [Verified by tests, effect on production load Unmeasured]
- the table leaves the Realtime publication, and no-op rewrites are skipped (trigger `WHERE ... IS DISTINCT FROM`);
- the client reads through `LeaderboardRepository` (60 s TTL, one shared in-flight request, last good reading kept when a
  refresh fails), refreshes on open / resume / pull;
- `leaderboard_my_rank()` returns "my rank" as one row (index range count) instead of shipping the list.

### F-3  `seed_daily_financial_todos(p_user_id)` could be called for anyone — [Verified], FIXED (security)
`SECURITY DEFINER`, no fixed `search_path`, no `auth.uid()` check, default `EXECUTE` to everyone. Proven on a disposable
database with the **original** function: user A calling it for user B created 5 rows for B (0 → 5), and an anonymous caller was
allowed. Not data disclosure, but write access across users and table bloat. The new version acts only when
`p_user_id = auth.uid()`, pins `search_path`, and revokes `public, anon`. Same signature, so the app keeps working.

### F-4  Missing indexes on `user_id` — [Verified], FIXED
`career_entries`, `knowledge_entries`, `health_entries`, `achievements`, `quests` had no index at all, and
`finance_reward_events` had none for time ordering. Two costs: every RLS-filtered read scans the table, and **deleting an
account** (REQ-SEC-04, cascade) scans each of these tables once per user. Added; rollback drops them.

### F-5  Policies evaluated `auth.uid()` once per row — [Verified], FIXED
Five older policies used `user_id = auth.uid()` (the newer migrations already use `(select auth.uid())`). The wrapped form lets
Postgres compute it once per statement. Same access; only the text changed (a test asserts every one of the five). Speed-up
[Unmeasured].

### F-6  Things I checked that are fine — [Verified]
- Newer tables use composite ownership keys and `(select auth.uid())`; `ingest_web3_activity` is `service_role` only.
- `transactions (user_id, date desc)` exists, plus partial indexes for the ledger model.
- Money-moving RPCs are idempotent and `security invoker`; an idempotency purge function exists.
- Leaderboard is not realtime anywhere else: `grep "\.channel("` over `lib/` now finds nothing.

## 3. Target architecture at scale

```text
Flutter app ──HTTPS──► Supabase API gateway (PostgREST, pooled) ──► Postgres (RLS on every table)
     │                                                              ├─ RPC: money writes (idempotent, invoker)
     │                                                              ├─ RPC: server metrics (monthly_cashflow, balances, fv1…)
     │                                                              └─ read replicas / cache later, only when measured
     ├──► Edge Functions: ai-proxy (quota), import processing, export, deletion
     └──► On-device: capture (Android), OCR, local ledger (works offline; cloud is opt-in, D-02)
```

Design rules that keep it scalable:
1. **Compute near the data.** A screen never downloads rows to total them. Totals are RPCs returning a handful of numbers.
2. **Lists are keyset-paged** (50 rows, cursor = `(date, id)`), never "load all".
3. **No push fan-out on shared tables.** Per-user live data may use Realtime scoped by `user_id`; shared boards are pulled and cached.
4. **Every write path is idempotent** so retries (bad networks are normal in Indonesia) never double-post.
5. **Every user-owned table has `user_id` first in an index** and an RLS policy using `(select auth.uid())`.
6. **Caches are a convenience, not a source of truth**: snapshots and TTL caches can be rebuilt; invariant I-16 stays tested.

## 4. Reliability targets (proposed; to be agreed, not yet measured)

| Objective | Proposal | How to measure |
|---|---|---|
| Quick-add success (write committed or clean error, never half) | ≥ 99.5% of attempts | RPC success rate by code |
| p95 latency, read RPC | < 300 ms server-side | `pg_stat_statements`, API logs |
| p95 latency, money write RPC | < 500 ms | same |
| Cold start to dashboard (mid-range Android) | < 2.5 s on 4G | device lab / Crashlytics traces |
| Data loss | RPO ≤ 24 h without PITR; ≤ minutes with PITR | restore rehearsal (not done) |
| Double-posting | 0 | I-17 test + reconciliation job |
| Cross-user read/write | 0 | I-19 test, extended to every new table |

## 5. Open work, in priority order

| ID | Work | Why | Blocked by |
|---|---|---|---|
| O-1 | Switch Beranda and Transaksi to `monthly_cashflow`, `account_balances` and keyset lists; cap the legacy loader at the last ~3 months while M3 backfill runs | Fixes F-1, the largest per-user cost | M3 backfill of legacy rows (`legacy_rows`), and the UI direction decision (files are mid-redesign) |
| O-2 | Staging Supabase project and a **load test** (see §6) before any public beta | Everything above is reasoning, not measurement | Your call to create the project |
| O-3 | Apply the migration to staging, run `EXPLAIN (ANALYZE, BUFFERS)` on the 6 hot queries (§6) with ≥ 1 M synthetic rows | Confirms F-4/F-5 gains | O-2 |
| O-4 | Rate limiting on core RPCs and import (contract §6 says Planned) | Protects against a buggy client or abuse | design of limits |
| O-5 | Observability: structured error codes already exist; add client crash/perf reporting and a slow-query review routine | You cannot defend an SLO you cannot see | tool choice |
| O-6 | Schedulers: idempotency-key purge (7 d), uploaded-file purge (30 d), export-link expiry (24 h) per D-05 | Functions exist; nothing runs them | `pg_cron` or an Edge scheduled function |
| O-7 | `account_balance()` per account scans all posted rows of the account; fine to tens of thousands of rows, then use `balance_snapshots` as a cache | Heavy users | measurement from O-3 |
| O-8 | Backups/PITR plan, restore rehearsal, and runbook | RPO/RTO claims | plan choice |
| O-9 | Read-your-own-write after money writes while offline: queue design (MVP says money writes need a connection) | UX on poor networks | product decision |

## 6. Load-test plan (not run)

Goal: prove the SLOs in §4 at **5× the expected peak** on a staging project, before a public beta.

Data: seed 5,000 users × 24 months × 40 transactions = 4.8 M rows (synthetic, `DEMO` naming, never production data).

Scenarios (each as a weighted user journey): sign-in → dashboard (cashflow RPC + balances + first transaction page) →
quick-add expense (30% of sessions) → transfer (5%) → leaderboard open (10%) → weekly review (2%).

Hot queries to `EXPLAIN (ANALYZE, BUFFERS)`: keyset list by `(user_id, date, id)`; `monthly_cashflow`; `account_balances`;
`leaderboard_my_rank`; top-100 board; account deletion cascade for one heavy user.

Pass criteria: the §4 table at peak, zero cross-user rows, zero double-posts (replay each write with the same key), error rate
below 0.5%, no query using a sequential scan on a user-owned table. Record results in `implementation/FEATURE_STATUS.md`.

A k6 script was **not** written: nothing here may be presented as a measurement until it has run.

## 6b. Cost shape [Unmeasured]
Egress and database size dominate, not compute. F-1 is the main egress driver; fixing it should cut transfer by one to two
orders of magnitude for heavy users. Check the current Supabase plan limits for database size, egress, Realtime connections and
Edge Function invocations on the pricing page before choosing a plan; do not rely on figures from memory.

## 7. How to re-verify what is claimed here

```sh
cd supabase/tests && npm test            # 113 tests, includes scale_hardening.test.mjs (migration, rollback, security)
flutter test test/leaderboard test/api   # repository and cashflow API tests
flutter analyze lib/feature/leaderboard lib/core/api test/leaderboard test/api
```

What these do **not** prove: behaviour on a real Supabase project, real Realtime delivery, real query plans at volume, or
device performance. That is O-2/O-3.

## 8. Decision log additions

| ID | Decision | Status |
|---|---|---|
| D-15 | Shared boards are pulled and cached, never pushed through Realtime. Per-user live data may use Realtime scoped by `user_id`. | Default adopted (this change) |
| D-16 | Totals are server RPCs with `formula_version`; clients never sum an unbounded history. Legacy rows are counted, not guessed. | Default adopted (this change) |
| D-17 | Any `SECURITY DEFINER` function takes no caller-supplied user id, pins `search_path`, and revokes `public, anon` unless there is a written reason. | Default adopted (this change) |
