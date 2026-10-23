# Database schema

Status: **Phase 3 DRAFT v0.1**. Source of truth for column-level detail is the migration SQL; this document explains
the design, what is migrated now, what is deliberately deferred, and how the old and new models coexist.
Semantics (what a transfer, income, net worth *is*) live in `architecture/financial-data-model.md`.

Engine: PostgreSQL (Supabase). Tested on PostgreSQL 17.4 (PGlite) — **not** yet on a real Supabase project.

---

## 1. Migrations

| File | State | Purpose |
|---|---|---|
| `supabase/migrations.sql` | existing (base) | profiles, user_stats, transactions, achievements, quests, … |
| `supabase/migrations/2026…_*.sql` (10 files) | existing | finance P0, journey, web3, import, inbox, ownership, membership, interim ledger sync |
| `supabase/migrations/20261015000000_accounts_opening_and_upload.sql` + rollback | **new (M2)** | `accounts.opening_balance_known` (unknown ≠ zero), balances view gains `opening_balance_known`, `opening_balance`, `opening_date`, `legacy_pocket_id`; RPC `upload_device_accounts` |
| `supabase/migrations/20261014000000_core_accounts_ledger.sql` | **new (Phase 3)** | accounts, income sources, transfer/refund/void semantics, balances, imports, audit, idempotency |
| `supabase/rollbacks/20261014000000_core_accounts_ledger.down.sql` | **new** | destructive rollback of the above (warns; legacy rows survive) |
| `supabase/tests/` | **new** | PGlite harness, fixtures (`fixtures/core_demo.sql`, DEMO data), tests |

Validation done: the full existing chain plus the new migration applies on a disposable Postgres; the new migration
re-applies without change; an upgrade from the previous state preserves every existing `transactions` row byte for
byte; the rollback restores the old delete policy and keeps legacy rows; the migration re-applies after rollback
(`supabase/tests/core_ledger.test.mjs`). **Not done:** applying anything to the configured Supabase project, a
backfill of real data, load testing, and concurrency tests (the harness is single-connection).

## 2. Conventions

- Primary keys `uuid default gen_random_uuid()`; deterministic ids only where idempotency needs them.
- Every user-owned table has `user_id uuid not null references auth.users(id) on delete cascade`.
- **Composite ownership:** parents expose `unique (id, user_id)`; children reference `(parent_id, user_id)`, so a row
  can never point at another user's parent.
- Money: `numeric(20,2)` for new tables; `transactions.amount` keeps its existing type (`numeric(18,2)` after the
  import migration; `bigint` in the oldest base — the migration supports both). Rates `numeric(20,8)`.
  No floating point.
- Timestamps `timestamptz default now()`. Calendar dates `date`.
- Text enums are `text` + `check (… in (…))` so a change is an ordinary migration, not an enum rewrite.
- Constraints are added `NOT VALID` then validated, so a large table is not locked for a full scan while adding.

## 3. Catalog

### 3.1 New in this phase (migrated)

| Table | Purpose | Key constraints |
|---|---|---|
| `accounts` | A place money lives or is owed | `unique(id,user_id)`; `type` ∈ cash,bank,ewallet,savings,credit,loan,investment,trading,other; `scope` ∈ personal,business,trading; `(type='trading') = (scope='trading')`; `is_liability` generated from type; liabilities need `opening_balance ≤ 0`; `currency ~ '^[A-Z]{3}$'`; `unique(user_id, legacy_pocket_id)` for idempotent upload of device pockets |
| `income_sources` | Named sources of income | `unique(id,user_id)`, `unique(user_id,name)`; `kind` list per data model §7; `continues_without_work` flag |
| `balance_snapshots` | User/import statement balances for reconciliation | FK `(account_id,user_id)`; `unique(account_id, as_of)` |
| `import_jobs` | One row per import/capture batch | parser id + version, file sha-256, status machine, counters |
| `imported_records` | One row per source row, normalized fields only | `unique(import_job_id,row_number)`; `row_hash` sha-256; `normalized` ≤ 8000 chars; status list |
| `audit_logs` | Who/what/when for new-model transactions and account opening changes | written by trigger only; normalized values only |
| `idempotency_keys` | Replay protection for money-moving RPCs | PK `(user_id,key)`; stores request hash + response |

### 3.2 Extended (existing table `transactions`)

New columns, all nullable or defaulted so legacy rows are untouched:

| Column | Meaning |
|---|---|
| `account_id` | Account of this leg (composite FK to `accounts`) |
| `kind` | `income`, `expense`, `transfer`, `refund`, `reversal`, `adjustment` (NULL = legacy row) |
| `status` / `voided_at` | `posted` or `voided` (soft delete), always set together |
| `currency` | Must equal the account's currency (trigger) |
| `transfer_group_id` | Shared by the two legs of a transfer |
| `reverses_id` | Original of a refund/reversal (composite FK to `transactions`) |
| `income_source_id` | Income only |
| `import_record_id` | Traceability; unique (one transaction per imported record) |
| `fx_rate`, `fx_rate_date`, `fx_source` | Required together on cross-currency transfer legs |
| `revision`, `updated_at` | Bumped by trigger on every update |

Direction is still the existing `type` (`income` = inflow, `expense` = outflow). A transfer is stored as an `expense`
leg and an `income` leg with `category = 'Transfer'`, so the current app (which recognises transfers by that category)
keeps excluding it from income and spending.

**Constraints on new-model rows** (`kind IS NOT NULL`): needs an account; amount positive, < 10^13, ≤ 2 decimals;
`kind='transfer' ⇔ transfer_group_id`; `kind in (refund, reversal) ⇔ reverses_id`; `status='voided' ⇔ voided_at`;
fx fields all-or-nothing and rate > 0; income source only on income; account rows must be income/expense type.
**Deferred (commit-time) triggers:** a transfer group has exactly two legs, one owner, two different accounts,
opposite directions, equal amounts (or fx on both), same scope, posted/voided together; linked refunds/reversals never
exceed the original and refer to a posted original (the original row is locked first so concurrent refunds queue).
**Immutability trigger:** kind, direction, owner, links and import record never change; voided rows never change;
an original cannot be voided while live refunds/reversals exist.

### 3.3 Existing tables, unchanged here

`profiles`, `user_stats`, `financial_freedom_profiles`, `financial_goals`, `goal_contributions`, `budgets`, `debts`,
`debt_payments`, `investments`, `recurring_transactions`, `net_worth_snapshots`, `net_worth_entries`, `import_batches`,
`import_category_memory`, `transaction_inbox`, `xp_transactions`, `finance_*`, `membership_*`, `web3_*`,
`leaderboard_entries`, `ai_usage`, `ledger_transactions`, `ledger_sync_ops` and others. They keep working; see §5 for
their planned fate.

### 3.4 Designed, migration deferred (written when the module is built)

Not created now so no unused tables ship. Outline only:

| Table | Module | Notes |
|---|---|---|
| `businesses`, `clients`, `projects`, `invoices`, `invoice_payments` | business | Invoice status derived from payments; `Σ payments ≤ amount` enforced by a deferred trigger like the refund cap; accounts gain `business_id` |
| `boundary_transfers` purposes | business/trading | Adds `purpose`, `capital_returned`, `profit_withdrawn` to the transfer model (data model §6); lifts the same-scope restriction |
| `trading_accounts` (or account extension), `instruments`, `trades`, `executions`, `positions` | trading | FIFO matching; fees per execution; marks with dates |
| `assets`, `asset_lots`, `asset_valuations` | investments/net worth | Cost basis, valuation points, average-cost sale |
| `financial_snapshots` | freedom | Monthly cache with `formula_version`; must equal recomputation |
| `transaction_categories`, `tags` | transactions | Today categories are free text; custom categories are on-device |
| `achievements`, `user_achievements`, reward ledger | gamification | Existing XP tables reused; see data model |
| `user_preferences` | profile | Base currency, locale, week start, time zone, enabled modules |

## 4. Indexes

`transactions`: `(user_id, account_id, date) WHERE status='posted'`, `(transfer_group_id)`, `(reverses_id)`,
`(income_source_id)`, unique `(import_record_id)`, unique `(id, user_id)`; existing `(user_id, date desc)` stays.
`accounts`: `(user_id) WHERE archived_at IS NULL`, unique `(user_id, legacy_pocket_id)`. `imported_records`:
`(import_job_id, status)`, `(user_id, row_hash)`. `audit_logs`: `(user_id, at desc)`, `(entity, entity_id)`.
`idempotency_keys`: `(created_at)`. Index choices are reasoned, not benchmarked; revisit with real data volumes.

## 5. Coexistence with the existing model and planned fate

| Existing | Fate |
|---|---|
| `transactions` without `kind` | Remains valid. Clients may promote a row by setting `kind` + `account_id` (the constraints and triggers then apply). Legacy `'Transfer'` expense/income pairs are promoted pair-wise by setting `kind='transfer'` and a shared `transfer_group_id` in one transaction — the deferred trigger rejects an invalid pairing |
| `saving` / `investment` types | Not valid on account-bound rows; to be replaced by transfers/asset purchases |
| `debts`, credit pockets | Become liability accounts (`credit`, `loan`) |
| `net_worth_entries`, `net_worth_snapshots` | One net-worth definition; entries retire, snapshots become a cache |
| `import_batches`, `transaction_inbox` | Superseded by `import_jobs` / `imported_records` (no data moved yet) |
| `ledger_transactions`, `ledger_sync_ops` | Interim capture-sync tables; superseded when capture flows into `transactions` |
| `recurring_transactions.account_id text` | Becomes `uuid` referencing `accounts` in a later migration |

No data is migrated by this phase. Backfill (device pockets → accounts, note prefix → `account_id`, transfer pairing)
is a separate, reviewed step with a dry run on staging (architecture §11).

### Device accounts (M2)
`upload_device_accounts` creates personal-scope accounts from the on-device pockets, once per `(user, legacy_pocket_id)`. The client maps pocket types (trading, crypto → `investment`; a credit pocket's debt becomes a negative opening balance; a zero balance → unknown). One bad item is rejected without stopping the rest. Not yet run against real data.

## 6. Soft deletion, retention, deletion of a user

- **Soft delete:** new-model transactions are *voided*, never hard-deleted by clients (RLS). Voided rows stay for audit and
  are excluded from every total. Legacy rows can still be hard-deleted as before.
- **Retention (proposed, to confirm in D-05):** `idempotency_keys` 7 days (`purge_old_idempotency_keys`, service role,
  scheduled job — the schedule itself is not created yet); `audit_logs` kept while the account exists; `imported_records`
  and storage files per import-retention window (default 30 days for files, rows kept with the job).
- **Account deletion:** deleting the `auth.users` row cascades to every table above (tested, including transfer pairs).
  Storage objects are removed by the deletion Edge Function (not built yet).

Rollbacks run in reverse order: `20261015…down.sql` first, then `20261014…down.sql`.

## 7. Known limitations (stated, not hidden)

- Same-scope transfers only; boundary transfers (business/trading) come with those modules.
- Unique-constraint errors can reveal to someone who already knows another user's UUID that the key exists
  (e.g. `import_record_id`, `(account_id, as_of)`); UUIDs are unguessable and nothing else is disclosed.
- The harness is single-connection: the row lock that serializes concurrent refunds is designed and present but not
  exercised by a concurrency test.
- `account_balances` computes each balance with a function per row; fine for personal-scale data, to be revisited with
  a materialized cache if a user has very many accounts or rows.
- Recurring rules, budgets and goals are not yet tied to `accounts`.
