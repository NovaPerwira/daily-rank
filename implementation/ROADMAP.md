# Roadmap

Status: **Phase 5 DRAFT v0.1**. Ordered work with dependencies and exit gates. Sizes are relative (S/M/L), not time estimates —
no calendar dates are promised because none have been measured. Current state lives in `implementation/FEATURE_STATUS.md`.

Decisions already taken: one Flutter codebase for all platforms (D-01); capture stays local, cloud is opt-in (D-02); brand
"Daily Rank" (D-03); Supabase is the system of record (D-06); transport per `API/API_CONTRACT.md` (D-13).
Still open: **D-05** legal/retention review (blocks M5 file retention and public launch); the application-id/brand alignment plan.

---

## 1. Dependency graph

```text
M0 Foundation ──► M1 Auth/Profile ──► M2 Accounts/Onboarding ──► M3 Transactions/Transfers ──┬─► M4 Dashboard/Goals ──┬─► M7 Freedom ──┐
                                                                                             │                       │               │
                                                                                             ├─► M5 Import/Capture ──┘               ├─► M8 Gamification/Weekly review
                                                                                             │                                       │
                                                                                             ├─► M6 Multi-income ───────────────────►┘
                                                                                             │
                                                                                             └─► M9 Business ──► M10 Trading/Investments
                                                                                                                         │
                                                                              M4 + M7 ───────────────────────────────────┴──► M11 AI assistant ──► M12 Production readiness
```
M12 also gates every earlier milestone's public release; security/RLS audit of older tables happens there.

## 2. Milestones

Generic definition of done for every milestone: requirements' acceptance criteria met · invariants it touches have passing tests ·
screens meet `ux/navigation-and-screens.md` §9 · `FEATURE_STATUS.md` updated · migrations have a tested rollback ·
`flutter analyze` clean for new code · no claim without a run.

### M0 — Foundation (S–M) — **in progress (2026-10-23)**
- Repository hygiene: **done on branch `m0-restructure-snapshot`** (5 commits; `main` untouched). Finding: HEAD still held the older `lib/features` tree, so the current app existed only as untracked files; a verified snapshot archive was also written outside the repo (`../backups/daily-rank-snapshot-2026-10-23.tgz`). Next: owner reviews the branch and merges; line-ending warnings (CRLF) are cosmetic.
- CI: `.github/workflows/ci.yml` and `tools/check_all.sh` written (**the workflow has not run on GitHub yet**).
- Make the SQL test harness the migration gate (all migrations on a disposable Postgres on every change).
- Stale legacy docs marked (`docs/*`). Done.
- Brand alignment: decision D-14 recorded (keep application id, package and URL scheme; rename only visible names). Not applied yet.
- Environment documentation: `implementation/ENVIRONMENT.md` written.
- **Gate:** CI green on a clean checkout; one command reproduces the numbers in `FEATURE_STATUS.md`.

### M1 — Authentication and profile (S–M; mostly exists)
- Verify sign-up/verification/recovery/session refresh on a device; add `user_preferences` (base currency, locale, week
  start, time zone, enabled modules); account export and deletion Edge Functions (design from API contract §7.6).
- **Depends on:** M0. **Gate:** session-expiry and deletion tests (cascade already proven in SQL); export contains all user tables.

### M2 — Onboarding and accounts (M) — **accounts part built (2026-10-23); S-03 and S-17 not yet**
- Done: `AccountsApi` + `SupabaseAccountsApi`, unknown-opening-balance migration, `upload_device_accounts`, S-16 Rekening screen with preview-then-upload banner, tests (SQL 13, Dart 47). Not done: S-03 first-setup integration, S-17 reconciliation (needs the transactions API, M3), WalletStore still the source for transactions until M3 backfill, nothing run against a real Supabase project or a device.
- Supabase-backed `LedgerApi` (accounts part), S-03/S-16/S-17, device-pocket upload (idempotent via `legacy_pocket_id`),
  "unknown ≠ zero" opening balances.
- **Depends on:** M1; database (done). **Gate:** account RLS tests (done) + Dart tests with a fake `LedgerApi`; upload twice creates once.

### M3 — Transactions and internal transfers (L) — **the correctness core**
- `LedgerApi` transactions part: list (keyset), create, transfer, refund/reversal, void, revision-checked edit; S-11…S-15.
- Backfill: link existing transactions to accounts (note prefix → `account_id`), pair legacy `'Transfer'` rows, put unpaired ones
  in review; dry run on staging with a before/after report.
- Replace client calculations (C-01, C-02, C-04) with the shared model; legacy `saving/investment` types converted via transfers.
- **Depends on:** M2. **Gate:** invariants I-01…I-05, I-15, I-17, I-18 and worked examples E1–E3 pass in SQL **and** Dart;
  backfill report reviewed; old-vs-new monthly totals compared on real staging data with differences explained.
- **Risk:** the backfill touches real user history → additive columns only, reversible, dry run first.

### M4 — Dashboard and financial goals (M)
- Server functions for balances, cash-flow summary, savings rate, emergency-fund coverage, net worth (one definition, C-03),
  monthly snapshots as a cache; S-10/S-35; goals with **allocations** (new table) and budgets tied to accounts.
- **Depends on:** M3. **Gate:** I-03, I-13, I-14, I-16; vectors for savings rate and emergency fund (incl. unknown inputs).

### M5 — Import, capture and duplicate detection (L)
- Wire `import_jobs`/`imported_records` into the existing importer; `confirm_import_records` and `undo_import_batch` RPCs
  (idempotent per record); unify S-18 with the capture queue; private Storage bucket, size/type limits, retention job.
- Capture outputs flow into the canonical `transactions` (retire `ledger_transactions`, D-06); source-to-account mapping
  settings; verified source registry **only with sanitized real samples from the owner**.
- Decide: background sync (WorkManager or a headless engine) — currently sync runs only while the app is open.
- **Depends on:** M3; D-05 for retention. **Gate:** I-17, I-20, duplicate-import and malformed/oversized-file tests, undo test,
  device test matrix for capture (Android versions/OEMs) recorded.

### M6 — Multi-income management (M)
- `income_sources` UI (S-30), link income to sources, concentration (largest share, HHI) and stability (≥ 6 months),
  recurring income proposals (user-confirmed).
- **Depends on:** M3, M4. **Gate:** vectors for concentration/stability boundaries; business/trading kinds stay hidden until their modules exist.

### M7 — Financial freedom calculations (M)
- Server function `fv1` with explicit assumption parameters, three scenarios, data coverage; S-34; remove the old client plan (C-05).
- **Depends on:** M4, M6. **Gate:** worked example E7 reproduced **independently** (the numbers in the data model were produced by a
  scratch script and are not yet test-verified); boundary tests (no income, zero gap, SWR bounds, 600-month cap); UI never shows a single date.

### M8 — Gamification and weekly review (S–M)
- Align reward rules with REQ-GAM-01 (healthy behaviours only), remove random/gacha rewards from the core path, weekly review
  (S-36) with server-awarded once-per-week XP; achievements on the existing XP ledger.
- **Depends on:** M3–M7 data. **Gate:** reward dedup tests (exist for the ledger) extended; no reward references P&L, trade count or risk.

### M9 — Business and freelance, optional (L)
- Tables and RPCs: businesses, clients, projects, invoices, payments (cap by deferred trigger), boundary transfers with purposes
  (lifts the same-scope restriction, data model §6); S-60; cash-basis reports.
- **Depends on:** M3, M6. **Gate:** I-06, I-07, I-08 and example E4; RLS isolation tests for every new table.

### M10 — Trading and investments, optional (L)
- Trading accounts, instruments, executions, FIFO matching, fees, realized/unrealized, equity identity (I-09…I-12), drawdown/expectancy
  with incomplete-data handling; assets, lots, valuations, average-cost sale (I-13, I-14); CSV import adapters (only verified formats);
  S-70/S-80. Broker/exchange API adapters only after a provider's capabilities are verified.
- **Depends on:** M9 (boundary-transfer mechanism), M3. **Gate:** examples E5, E6; property tests for equity identity; metrics refuse incomplete records.

### M11 — AI assistant and advanced analytics, optional (M–L)
- Edge Function `assistant` (JWT, quota, minimal period-scoped context, read-only calculator tools, citations, proposals only);
  categorization suggestions feeding S-18; prompt/data-minimization review; evaluation set with refusal cases (guarantees, missing data).
- **Depends on:** M4, M7 (and M5 for categorization). **Gate:** a proposal never mutates data without a user tap (test); answers cite period and metric; quota test.

### M12 — Production readiness (M)
- Security review incl. RLS audit of all pre-existing tables (not done), storage policies, secrets, rate limiting for core RPCs and imports,
  idempotency-key retention job; performance review (balances at scale, indexes with real volumes, concurrency tests for refunds and edits);
  backup/restore rehearsal; migration validation on a staging Supabase project; accessibility/text-scale matrix; release (minified APK/AAB)
  verification, store listing and policy declarations (notification access); final test report; deployment and rollback docs.
- **Gate:** every "not verified" item in the docs is either verified or listed as an accepted risk by the owner.

## 3. Cross-cutting tracks

| Track | Work | Starts |
|---|---|---|
| Design system and accessibility | tokens, components, guideline tests per screen | M2 |
| Localisation | string keys, `api.error.*` messages, Indonesian first | M2 |
| Observability | counters/latency without personal data, `request_id` | M3 |
| Data protection | retention jobs, export/deletion, log hygiene audit | M1, finished M12 |
| Documentation | keep architecture/data-model/API/FEATURE_STATUS in step with code | every milestone |

## 4. Rollout and risk control

- **Feature flags** (in `user_preferences`/remote config): `ledger_v2` (new reads/writes per user), module toggles. Internal users first,
  then a small cohort; roll back by flag, not by data.
- **Migrations:** additive → backfill → switch reads → remove old. Each has a tested down script (core one exists) and a staging dry run.
- **Compare before switching:** for M3/M4 run old and new calculations side by side on staging data and record every difference.
- **Stop conditions:** any reconciliation mismatch in staging, any failed invariant test, any RLS cross-user read.

| Risk | Mitigation |
|---|---|
| Backfill corrupts history | additive columns, dry run + report, unpaired rows go to review, no destructive step before sign-off |
| Two data models drift (legacy vs. new) | one write path (RPC), promotion not duplication, retire legacy tables only after M5 |
| Scope creep into accounting | cash basis, single-entry with paired legs, no tax/payroll/inventory (data model §19) |
| Unverified Supabase behaviour | M12 staging validation; keep the PGlite harness as the fast gate, not as proof |
| No verified bank/broker formats | adapters ship disabled; formats only from sanitized samples the owner provides |
| Dirty repository / no CI | M0 first |

## 5. Next actions (when you say go)

1. **M0:** inventory the 129 uncommitted paths into proposed commits for your approval; add CI; fix doc drift.
2. **M2 kickoff:** implement the Supabase-backed `LedgerApi` for accounts and the S-16 screen against the existing contract.
3. In parallel, you decide: D-05 (retention/legal wording), and whether the application id changes with the brand alignment.
