# Feature Status

Status date: 2026-10-23 · Phase reached: **Phase 5 (UX and implementation plan)** · Maintained by hand; update with every change.

Legend: **Verified** = tests exist and were run successfully · **Present** = code exists, not verified by this audit ·
**Partial** · **Missing** · **Conflict** = exists but contradicts `architecture/financial-data-model.md`.

## 1. Documents

| Document | State |
|---|---|
| `product/PRD.md` | Draft v0.1 written |
| `architecture/financial-data-model.md` | Draft v0.1 written (definitions, invariants I-01…I-20, vectors E1–E7, conflicts C-01…C-12) |
| `architecture/architecture.md` | Draft v0.1 written (decision log D-01…D-12) |
| `database/schema.md`, `database/RLS.md` | Draft v0.1 written (Phase 3) |
| `supabase/migrations/20261014000000_core_accounts_ledger.sql` (+ rollback, tests, DEMO fixture) | Written and tested on a disposable Postgres; **not applied to any Supabase project** |
| `API/API_CONTRACT.md`, `API/contract_vectors.json`, `lib/core/api/*` | Draft v0.1 written (Phase 4) |
| `ux/navigation-and-screens.md` | Draft v0.1 written (Phase 5) |
| `implementation/ROADMAP.md` | Draft v0.1 written (Phase 5) |

## 2. Modules vs master prompt

| Module | Status | Evidence / gap |
|---|---|---|
| A. Auth & profile | Present | Supabase Auth, profile, onboarding assessment; account deletion/export not verified |
| B. Onboarding | Present | Assessment + setup; "unknown ≠ zero" not fully applied (legacy zero defaults) |
| C. Accounts | **Partial (M2)** | Server accounts, unknown opening balance, device-pocket upload and the Rekening screen are built and tested (SQL + fake-gateway Dart tests); transactions still use the device pocket link until the M3 backfill (C-07); not run against a real project or device |
| C. Income/expense | Present | `transactions`; kinds limited to income/expense/saving/investment |
| C. Transfers | **Conflict** | Category-text pairing (C-01) |
| C. Refunds | **Conflict** | Inconsistent between summaries (C-04) |
| C. Budgets, goals, recurring | Present | Tables + UI; goal allocation vs expense semantics unverified |
| C. Assets/liabilities/net worth | **Conflict** | Three net-worth sources; `saving`/`investment` types do not move balances (C-02, C-03, C-08) |
| D. Manual entry | Present | |
| D. Import (CSV/XLS/XLSX/PDF/paste), dedup, inbox, undo | Present | Importer + `import_transactions` RPCs; format coverage is limited to what the parser handles |
| D. Receipt OCR | Present | ML Kit on-device (mobile only); AI fallback opt-in |
| D. Notification capture (Android) | **Verified (JVM only)** | 138 Kotlin tests + 21 SQL tests passed; production registry is empty (no verified source apps); not run on a device |
| E. Multi-income | Missing | No `income_sources`, no expected/invoiced/received states (C-10) |
| F. Freelance/business | Missing | |
| G. Trading journal | Missing | `investments` holds quantity/price only (C-09) |
| H. Investments/assets | Partial | Holdings with current price; no valuation history or realized gains |
| I. Financial freedom | **Conflict** | Present but formula differs from `fv1` (C-05) |
| J. Dashboard/gamification | Present | Server XP ledger exists; random/gacha paths to be removed from the core path |
| J2. Tutup Hari + navigation v5 (2026-11-01) | **Partial (slice 1)** | Built on the existing check-in (`JourneyStore.checkIn`, quest key `daily:<date>:checkin`) and the Inbox: Tutup Hari screen, celebration screen, week strip, Beranda card, 4-tab bar, Catatan sub-navigation, Capaian hub. Local-first; not synced; not run on a device. Details: `implementation/tutup-hari-slice-1.md` |
| J3. Social (Liga, Teman streak, rujukan, Komunitas) (2026-11-02) | **Partial** | `supabase/migrations/20261102000000_social.sql` + rollback + 51 SQL tests passed (social + social_ops + social_fixes) on disposable Postgres; contract in `API/SOCIAL_API.md`; Dart client and screens (Liga, Teman streak, Ajak teman, Komunitas grup tertutup) with 17 tests, entries on the Capaian hub, hidden in Mode tenang. **Not applied to any Supabase project, never run against a real server or on a device, `league_settle` scheduled with pg_cron only where the extension exists, no referral reward, no admin UI, no Template / Tanya jawab / challenge-progress / Bagikan kartu screens (their backend exists)** |
| K. AI assistant | Partial | `ai-proxy` with quota; no assistant with tools/citations/confirmation |
| Web / desktop builds | Present (unverified) | Flutter targets exist; not built or tested in this audit (D-01) |
| Cloud sync of capture ledger | **Verified (SQL + engine tests)** | Interim `ledger_transactions` (C-11); not applied to any Supabase project; no WorkManager |

## 3. Verified results (what actually ran)

| Check | Result | Date |
|---|---|---|
| `flutter test` | 155 passed, 0 failed | 2026-10-23 |
| Gradle JVM unit tests (capture, ledger, sync) | 138 passed, 0 failed | 2026-10-23 |
| SQL tests for `20261013000000_ledger_sync.sql` (disposable in-memory Postgres, stand-in auth) | 21 passed | 2026-10-23 |
| SQL tests `supabase/tests/core_ledger.test.mjs` (core accounts/ledger migration, 2 users, disposable in-memory Postgres 17.4 with stand-in auth/storage) | 53 passed, 0 failed; mutation check (3 guards disabled) failed 6 tests as expected | 2026-10-23 |
| `test/api/api_contract_test.dart` (money, validators, shared vectors, error-code parity with SQL, models, cursor) | 28 passed | 2026-10-23 |
| SQL `supabase/tests/api_contract.test.mjs` (shared vectors + stable error codes on the real SQL) | 11 passed | 2026-10-23 |
| `supabase/tests/accounts_upload.test.mjs` (unknown opening balance, idempotent device upload, isolation, rollback) | 13 passed | 2026-10-23 |
| `test/accounts/*` (money text, pocket mapping, SupabaseAccountsApi on a fake gateway, error text, Rekening screen) | 47 passed | 2026-10-23 |
| `bash tools/check_all.sh` on the M0 branch (format, analyze, Flutter tests, Android JVM tests with --rerun-tasks, database tests) | all 6 steps PASS: Flutter 183, Kotlin 138, SQL 85; whole-project analyze still 69 existing hints | 2026-10-23 |
| `supabase/tests/scale_hardening.test.mjs` + migration `20261016000000_scale_hardening.sql` (indexes, initplan-safe RLS, leaderboard fan-out removed, `monthly_cashflow`, `leaderboard_my_rank`, `seed_daily_financial_todos` security fix, rollback) | 15 new tests; whole SQL suite 113 passed, 0 failed (was 98) | 2026-11-01 |
| `test/leaderboard/*`, `test/api/cashflow_api_test.dart` (repository TTL/stampede/partial failure; exact-Money cashflow parsing) | 12 passed; `flutter analyze` on the new code: no issues | 2026-11-01 |
| `test/closeday/*`, `test/nav/*` (week logic, Tutup Hari controller and screens, 4-tab bar, Catatan sub-navigation, route table, close-kind store) | 47 new tests passed; whole `flutter test`: 302 passed, 7 failed (the same 7 `accounts_screen_test` failures as before this work, 255 passed at the baseline) | 2026-11-01 |
| `flutter build apk --debug` / `--release` | built | 2026-10-23 |
| `flutter analyze` (whole project) | 69 issues (infos; 2 warnings in an untouched file) | 2026-10-23 |

Not verified: the 2026-11-01 migration on a real Supabase project (it is not applied anywhere), query plans at volume and any load test (`architecture/scale-and-reliability.md` §6); anything on a physical device; any live Supabase project; the claims in `docs/finance-p0-verification.md`
(its referenced tests and `lib/features/…` paths no longer exist).

## 4. Work lists

**Completed:** Phase 0 inspection; PRD, architecture and financial-data-model drafts; Phase 3 schema, RLS notes, core migration with rollback and tests.

**In progress:** none.

**Blocked on a decision:** D-05 (legal review; default applies until then). D-02 is decided (capture stays local, cloud is opt-in and needs an account). Phase 3 can start for the core tables; web-facing contracts cannot be finalized.

**Not started (in master order):** MVP modules 1–11 (Phase 6, starting with M0 foundation in `implementation/ROADMAP.md`) and production readiness (Phase 7). Deferred inside Phase 3: business, trading, investment, snapshot and preference tables (designed in `database/schema.md` §3.4, created with their modules).

**Repository hygiene:** resolved on branch `m0-restructure-snapshot` (6 commits; `main` untouched, nothing pushed). Before this, HEAD held the older `lib/features` tree and the current app existed only as untracked files.
committed; the doc set above lives untracked in `product/`, `architecture/`, `implementation/`.
