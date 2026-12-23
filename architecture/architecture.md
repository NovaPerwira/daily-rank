# Architecture — Personal Financial Freedom OS

Status: **DRAFT v0.1 (Phase 2)**. Describes the target architecture and how it relates to what exists today.
Definitions of money, transfers, income, net worth and freedom live in `financial-data-model.md` and are not repeated here.

---

## 1. Context

```text
                    ┌─────────────────────────┐
  Android / iOS ──► │  Flutter app (exists)   │──┐
                    └─────────────────────────┘  │   HTTPS (anon key + user JWT)
                    ┌─────────────────────────┐  │
  Browser ────────► │  Flutter web build      │──┤
                    └─────────────────────────┘  ▼
                                      ┌────────────────────────────────────────────┐
                                      │ Supabase                                   │
                                      │  Auth · Postgres + RLS · Storage           │
                                      │  SQL functions (RPC) · Edge Functions      │
                                      └──────────────┬─────────────────────────────┘
                                                     │ server-side only
                      ┌──────────────────────────────┼──────────────────────────┐
                      ▼                              ▼                          ▼
              AI provider (via ai-proxy)     Optional adapters           Google Play billing
                                             (OCR, bank/broker CSV/API)  (membership, exists)
```

Android-only, on-device: notification capture (listener + local ledger) and ML Kit OCR. They feed the same review/confirm
flow as every other input; they never write confirmed records on their own authority beyond the rules in §4.4.

## 2. What exists today (reuse inventory)

Verified by static inspection in Phase 0 (not a claim that every feature works on a device):

| Area | Existing | Reuse decision |
|---|---|---|
| Mobile app | Flutter 3.47.2 / Dart 3.13, Provider + GoRouter, package `life_rank`, `lib/feature/*` | **Keep**; evolve in place |
| Backend | Supabase (Auth, Postgres, RLS) with 10 SQL files in `supabase/migrations/`, Edge Functions `ai-proxy`, `membership`, `web3-sync`; project configured in the local `.env` | **Keep**; additive migrations only; never apply to the configured project without approval |
| Transactions | `transactions` (income/expense/saving/investment), importer (CSV/XLS/XLSX/PDF/paste, OCR, dedup, inbox, undo), recurring rules | **Keep importer pipeline**; migrate data model (§11) |
| Journey/finance | goals, budgets, debts, investments, net worth, freedom plan, health score (`lib/feature/journey`, `finance`) | **Rework calculations** to `financial-data-model.md`; keep UI shells |
| Gamification | server XP ledger with unique reward keys, check-ins, achievements | **Keep**; align rules with REQ-GAM-01; remove random/gacha paths from the core |
| Android capture | notification listener, local SQLite ledger, review queue, optional sync (`ledger_transactions`) | **Keep as staging**; route outputs into canonical flow (D-06) |
| AI | `ai-proxy` Edge Function with per-user daily quota | **Keep**; add data-minimization and tool-call confirmation |
| Web / desktop | Flutter `web/`, `windows/`, `linux/`, `macos/` targets exist in the project; their builds are not verified | Same codebase as mobile (D-01); verify per target before promising |
| Docs | `docs/*.md` (partly stale, see C-12) | Superseded by these documents; stale claims flagged |

## 3. Module boundaries

Each module owns its tables, its calculations and its UI. Cross-module access goes through the module's service
interface, never by reading another module's tables directly.

| Module | Owns | Depends on | Optional |
|---|---|---|---|
| `auth_profile` | profiles, preferences, deletion/export | Supabase Auth | no |
| `accounts` | accounts, balance snapshots, reconciliation | auth_profile | no |
| `transactions` | transactions, categories, tags, transfers, refunds, audit | accounts | no |
| `capture` | import jobs/records, parsers, OCR, notification capture, review queue, duplicate rules | transactions | no |
| `planning` | budgets, goals + allocations, recurring rules | transactions | no |
| `income` | income sources, expected/received tracking | transactions | no |
| `networth` | assets, liabilities-as-accounts, valuations, snapshots | accounts | no |
| `freedom` | `fv1` calculations, scenarios, saved assumptions | networth, income, transactions | no |
| `gamification` | XP ledger, achievements, habits, weekly review | all (read-only) | no |
| `business` | businesses, clients, projects, invoices, payments | accounts, income | **yes** |
| `trading` | trading accounts, instruments, trades/executions, positions, journal | accounts | **yes** |
| `investments` | holdings/lots, valuations, realized gains | networth | **yes** |
| `assistant` | prompts, tools (read-only calculators), usage quota | all (read) | **yes** |

Optional modules are off until enabled in settings (`profiles.modules`), hidden from navigation and onboarding, and
their tables are never required by core queries.

## 4. Data flows

### 4.1 Quick entry
Client form → validation (client for UX, **server authoritative**) → RPC `create_transaction(idempotency_key, …)` →
one database transaction (row + audit) → response → client refresh. Retried requests with the same key return the first
result.

### 4.2 Transfer
Client "Transfer" → RPC `create_transfer(from, to, amount, fx?, purpose?)` → both legs inserted in one transaction
with the same `transfer_group_id`; the database rejects unpaired/invalid legs (§6 of the data model).

### 4.3 Import
Upload (Storage, private bucket, size/type limits) → `import_job` → parser adapter (by detected format) → rows in
`imported_records` with status → duplicate/transfer matching → **review queue** → user confirms → RPC
`confirm_import_records(job, ids)` (idempotent) → transactions. Undo = void the batch. Raw files are deleted after the
retention window; parsed rows keep only normalized fields.

### 4.4 Android notification capture
Listener → on-device pipeline (supported sources only, template parser, conservative rules) → local ledger →
either (a) auto-recorded when the mode, confidence rules **and** the user's per-source account mapping allow it, or
(b) review queue. Confirmed items reach the canonical `transactions` through the same RPC as manual entry (no parallel
store once D-06 is implemented). Raw notification text is never stored or uploaded. Cloud use is opt-in and separate from
capture privacy.

### 4.5 Calculation
Authoritative metrics (balances, net worth, savings rate, emergency fund, concentration, `fv1`) are computed on the
**server** from records (SQL functions / views; `formula_version` returned) so web and mobile always agree. Clients may
show an instant local preview using a Dart implementation that must pass the **same** test vectors
(`financial-data-model.md` §18); on disagreement the server value wins.

### 4.6 AI assistant
Client → Edge Function `assistant` → verifies JWT, applies rate limit/quota → builds a **minimal, period-scoped context**
from server-computed figures (not raw rows unless needed) → model → response with citations (period, metric ids) and
fact/estimate labels. Tools are read-only calculators. Any proposed change (recategorize, create record) is returned as a
**proposal**; it is applied only after explicit confirmation by the user in the UI via the normal RPC.

### 4.7 Weekly review and gamification
Scheduled job (or on-open) computes the review from records; XP is awarded by the server once per `reward_key`;
clients cannot write XP.

### 4.8 Export and deletion
Export: server job produces a machine-readable archive (JSON + CSV) in private storage, signed URL, short expiry.
Deletion: user-confirmed RPC/Edge Function removes user data (cascade from `auth.users`), storage objects and queued
jobs; backups age out per §9. Audit log retains only a non-identifying deletion marker.

## 5. Authentication and sessions

Supabase Auth (email/password, OAuth where configured, password recovery). Clients hold the anon key and the user's
session; refresh tokens are stored in platform secure storage where available. The service-role key exists only in Edge
Function/CI secrets. Session loss never deletes local unsynced capture data.

## 6. Authorization

Defense in depth, in this order of authority:
1. **RLS on every user-owned table** (`user_id = auth.uid()`, with `WITH CHECK` on insert/update) — the real boundary.
2. Composite ownership: child rows reference parents by `(id, user_id)` so a row cannot point at another user's parent.
3. RPCs are `security invoker`; any `security definer` function needs a written justification and a fixed `search_path`.
4. Edge Functions verify the JWT, then act **as the user** for data access; service role is used only for cross-user
   system tasks (quota counters, scheduled jobs).
5. UI filtering is convenience only.
Details and policy text: `database/RLS.md` (Phase 3).

## 7. Integrations (adapter pattern)

```text
interface SourceAdapter {
  id, version
  capabilities(): { formats, needsCredentials, supportsApi }   // verified, not assumed
  parse(input) -> ParsedRecord[] | ParseError[]                // pure, no network where possible
}
```
- Adapters ship disabled until they have verified fixtures (sanitized, consented). The registry states the exact
  supported formats and says "unsupported" otherwise.
- No bank/broker API is assumed to exist. File import (CSV/statements) is the baseline; API adapters are separate,
  optional, and must document provider terms and credentials handling before implementation.
- Currency rates: provider behind an adapter; every stored conversion records `fx_rate`, `fx_rate_date`, `fx_source`.
- OCR: on-device (ML Kit) preferred; server OCR only as a documented fallback with explicit consent.

## 8. Security (summary; full review in Phase 7)

- No service-role or provider keys in clients; release builds ship none (already enforced for AI keys).
- Server-side validation of every write; ownership validated by RLS and checked again in RPCs.
- Idempotency keys on money-moving writes; unique constraints on natural keys (import row hash, external reference).
- Private Storage buckets; per-user path prefix; size/type limits; antivirus/format sniffing for uploads; short-lived signed URLs.
- Rate limits: sensitive RPCs and AI per user per day (existing `ai_usage` pattern generalized).
- Logging: no tokens, no raw notification/statement text, no full amounts in server logs; structured error codes only.
- Analytics: events carry stage/outcome, never amounts, notes or raw answers.
- Backups: managed Postgres backups with point-in-time recovery where the plan allows; restore procedure rehearsed and
  documented; deleted accounts disappear from backups when they age out (document the window).

## 9. Deployment topology

| Environment | Purpose | Notes |
|---|---|---|
| Local | development, SQL tests on a disposable Postgres | no connection to real projects |
| Staging | migration rehearsal, RLS tests, Edge Functions | separate Supabase project; seeded **demo** data clearly labeled |
| Production | users | migrations applied by CI/CLI from reviewed files; manual rollback plan per migration |

Clients: Flutter built per platform; web build served as static files from a CDN/static host (D-01). Edge Functions deployed by CI.
Secrets: platform secret stores; `.env` for clients carries only public identifiers.

## 10. Errors and observability

Uniform error envelope (`code`, `message`, `details`, `request_id`) from API/Edge Functions; client maps codes to
friendly text (never raw server messages). Metrics are counters/latencies without personal data. Money-moving failures
are never swallowed: the UI shows the outcome and the operation is retry-safe.

## 11. Migration strategy from the current state

Principles: additive first, backfill second, switch reads third, drop last; each step reversible until the final one;
user data never reset.

1. Add `accounts`, `transfer_group_id`, `kind`, `account_id`, `income_sources`, `status/voided`, `import_record_id`,
   `audit_logs`; keep existing columns.
2. Backfill accounts from device pockets (client uploads on next sign-in, idempotent) and from the `[[wallet:…]]` note
   prefix; backfill `account_id`. Unresolvable rows get a visible "Unassigned" account, never a silent guess.
3. Backfill transfers: deterministic pairing of existing `'Transfer'` expense/income rows (same date, amount, opposite
   direction); unpaired rows go to a review queue.
4. Convert `debts` → liability accounts; retire `net_worth_entries`; keep `net_worth_snapshots` as a cache.
5. Replace client-side calculations with server functions behind a feature flag; compare old vs new outputs on real
   data in staging and record differences before switching.
6. Retire `ledger_transactions` after capture outputs flow into the canonical model.

## 12. Testing architecture

- **Calculation tests:** pure functions with shared JSON vectors (E1–E7 plus boundaries) executed by Postgres tests,
  Dart tests.
- **Database tests:** run migrations on a disposable Postgres (PGlite/Docker), two-user RLS isolation, constraint tests
  (unpaired transfer, over-refund, over-payment, voided exclusion), idempotency, concurrency.
- **API tests:** validation, error envelope, pagination, idempotency replay.
- **Import tests:** fixtures per adapter, duplicate imports, malformed files, oversized input.
- **Client tests:** widget/golden for key flows, accessibility checks, offline behavior.
- **Device tests:** manual matrix for notification capture and permissions (cannot be replaced by unit tests).
CI blocks merges on failures; no feature is "complete" until its tests pass.

## 13. Decision log and open questions

| ID | Decision / question | Default (until changed) | Status |
|---|---|---|---|
| D-01 | Platforms: one **Flutter** codebase for Android (first), iOS, web and desktop. No Next.js app. Authoritative calculations stay on the server so every platform agrees | as stated | **Decided (owner)** |
| D-02 | Guest/local-only mode vs account-required | **Confirmed by the owner ("tetap lokal")**: on-device capture, parsing, review queue and ledger stay local and work without an account; nothing leaves the device unless the user opts in to cloud sync. The web client and any cloud feature require an account. | **Decided** |
| D-03 | Brand name | **"Daily Rank"** (owner). Package `life_rank`, application id `com.kavushion.liferank` and the UI label "kavushion" are aligned later by an explicit change | **Decided (owner)** |
| D-04 | Base currency | IDR only in MVP, schema ready for more | Default |
| D-05 | Legal/regulatory review and retention | **Defaults adopted on the owner's instruction ("rekomendasi mu aja")**, still subject to a real legal review before a public launch: UI wording says "estimate, not advice"; uploaded statement/receipt files are deleted after 30 days; parsed rows live with their import job; idempotency keys 7 days; audit rows while the account exists; export links expire in 24 hours; deleting an account removes user data and storage objects at once and backups age out on the provider schedule (document the window); no raw notification text is ever stored or uploaded | **Default adopted** |
| D-06 | Canonical store is Supabase Postgres; the device ledger is staging | as stated | Default |
| D-07 | Ledger style: single-entry rows with paired transfer legs, not a general double-entry ledger | as stated (see data model §19) | Default |
| D-08 | Money: exact decimals in DB, minor units/decimal types in code, no floats | as stated | Default |
| D-09 | Liabilities are accounts | as stated | Default |
| D-10 | Authoritative calculations on the server with shared test vectors | as stated | Default |
| D-11 | AI only through an Edge Function with quotas; proposals need confirmation | as stated | Default |
| D-14 | Brand "Daily Rank" rollout. **Recommendation adopted:** do NOT change the application id (`com.kavushion.liferank`), the Dart package name (`life_rank`), the Kotlin namespace, or the `kavushion://` deep-link scheme (the scheme is registered for Supabase OAuth and wallet callbacks; changing it breaks sign-in until the dashboard redirect URLs and the manifest are updated together). Change only user-visible names to "Daily Rank": Android label (app and listener service), iOS display name, web title/manifest, desktop window titles, in-app text, store listing. This is a separate small change with its own checklist | as stated | **Decided (owner delegated); label change not applied yet** |
| D-13 | Transport: PostgREST tables and views for reads and simple edits; database RPCs for money-moving writes (idempotent, `security invoker`); Edge Functions only for AI, file import processing, export and deletion. Stable error codes (`DETAIL = E_…`) on every database failure. See `API/API_CONTRACT.md` | as stated | **Decided (owner: "saranmu aja")** |
| D-12 | iOS parity for notification capture | not possible (platform); iOS gets import/OCR/manual only | Known limit |
| D-15 | Shared boards (leaderboard) are pulled and cached, never pushed through Realtime; per-user live data may use Realtime scoped by `user_id`. See `scale-and-reliability.md` F-2 | as stated | **Default adopted (2026-11-01)** |
| D-16 | Totals are server RPCs with `formula_version` (`monthly_cashflow`); clients never sum an unbounded history; legacy rows (`kind is null`) are counted, not guessed | as stated | **Default adopted (2026-11-01)** |
| D-17 | A `SECURITY DEFINER` function takes no caller-supplied user id, pins `search_path`, and revokes `public, anon` unless there is a written reason (`seed_daily_financial_todos` violated this; fixed in `20261016000000`) | as stated | **Default adopted (2026-11-01)** |

Scale, capacity and the defects found for "thousands of users": `scale-and-reliability.md`. Product strategy: `../blueprint/`.

Known risks tracked here: stale existing docs (C-12), parallel data models (C-11), data volume of backfills,
Play-store review of notification access, and the absence of any verified bank/broker format.
