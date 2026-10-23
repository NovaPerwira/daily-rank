# Row Level Security and access control

Status: **Phase 3 DRAFT v0.1**. Covers the tables and functions added or changed by
`20261014000000_core_accounts_ledger.sql`. It does **not** certify the older tables (see §6).

---

## 1. Principles

1. RLS is enabled on every user-owned table; a client can only reach rows where `user_id = auth.uid()`.
2. Policies use `(select auth.uid())` so the value is evaluated once per statement.
3. `WITH CHECK` on insert and update, so a row cannot be created for, or handed to, another user.
4. Composite foreign keys `(parent_id, user_id)` stop a row pointing at another user's parent even if RLS were
   misconfigured on the child.
5. Grants are minimal: `revoke all … from public, anon, authenticated`, then grant only what the client needs.
   `anon` has no access to any of these tables or functions.
6. RPCs are `security invoker`: RLS applies to every statement they run. The single `security definer` function is
   `audit_row()` (§4).
7. The service-role key never reaches a client. Only scheduled/system tasks use it.

## 2. Policy matrix (authenticated role)

| Table | select | insert | update | delete | Notes |
|---|---|---|---|---|---|
| `accounts` | own | own | own (check) | own | `accounts_guard` blocks changing type/scope/currency once used |
| `income_sources` | own | own | own (check) | own | |
| `import_jobs` | own | own | own (check) | own | |
| `imported_records` | own | own | own (check) | own | FK to own job only |
| `balance_snapshots` | own | own | own (check) | own | FK to own account only |
| `audit_logs` | own | **none** | **none** | **none** | written by trigger only |
| `idempotency_keys` | own | own | own (check) | **none** | expired by a service-role job |
| `transactions` | own (existing) | own (existing) | own (existing, with check) | **own AND `kind IS NULL`** | new-model rows are voided, not deleted; this tightens the old policy |

"own" = `user_id = (select auth.uid())`.

## 3. Function access

| Function | Invoker | Granted to | Purpose |
|---|---|---|---|
| `create_transaction`, `create_transfer`, `void_transaction` | invoker | `authenticated` | idempotent writes |
| `upload_device_accounts` | invoker | `authenticated` | idempotent import of the caller's own device accounts (always the caller; scope fixed to personal) |
| `account_balance`, `reconciliation_difference`, view `account_balances` (`security_invoker = true`) | invoker | `authenticated` | reads |
| `purge_old_idempotency_keys` | invoker | `service_role` only | retention |
| `check_transfer_group`, `check_reversal_link`, `transactions_before_write`, `accounts_guard` | invoker (triggers) | not callable by clients | integrity |
| `audit_row` | **definer** | not callable by clients | audit trail |

All use `set search_path = ''` and schema-qualified names.

## 4. The one `security definer` function

`audit_row()` writes `audit_logs`, a table clients cannot insert into. It is justified because: it takes no
parameters (only the row that fired the trigger), writes only normalized values (kind, type, amount, currency, ids,
changed fields — never notes or raw text), has a fixed `search_path`, and `execute` is revoked from every client role.

## 5. Tests that back these statements

`supabase/tests/core_ledger.test.mjs` (PGlite, two users A and B, run on 2026-10-23 — see FEATURE_STATUS):

- B cannot read, update or delete A's accounts, income sources and import jobs; B cannot create rows owned by A.
- anon is denied on every new table and function.
- audit rows: owner can read, nobody can insert, update or delete.
- B cannot attach a transaction to A's account, source, original, import record, job or snapshot account.
- Clients cannot hard-delete new-model rows; legacy deletes still work.
- Idempotency keys are private; a key cannot be reused for a different request.
- Deleting a user removes all their rows without trigger errors and leaves other users untouched.
- Mutation check: disabling the transfer-pairing trigger, the refund cap, or the delete restriction makes 6 tests fail.

`supabase/tests/ledger_sync.test.mjs` covers the optional capture-sync tables (21 tests).

## 6. Not covered by this phase (must be audited in Phase 7)

The older tables (`profiles`, `user_stats`, `financial_*`, `budgets`, `debts`, `investments`, `net_worth_*`,
`import_*`, `transaction_inbox`, `xp_transactions`, `finance_*`, `membership_*`, `web3_*`, `leaderboard_entries`,
`ai_usage`) were **not** re-audited here. Their migrations show owner policies and server-only writes for XP and
membership, but that is a reading of the SQL, not a verified result. Storage bucket policies (avatars exist; the
private bucket for statements and receipts does not) are not designed yet.

## 7. Threat notes

| Threat | Mitigation | Residual |
|---|---|---|
| Client inserts a row for another user | RLS `WITH CHECK`, composite FKs | none known |
| Client unpairs a transfer or forges a refund | deferred triggers, immutability trigger, no direct delete | none known in tests |
| Replayed request double-posts | idempotency keys + request hash | key table readable/writable by its owner only; tampering affects only that owner |
| Probing another user's ids | unguessable UUIDs; unique-violation can confirm existence of a known id | accepted, documented (schema.md §7) |
| Audit tampering | no client write grants | a database admin can still alter it |
| Service-role misuse | key only in server secrets; one function granted to it | process control, not a database control |
| Concurrent refunds exceed the original | original row locked before the sum check | not exercised by a concurrency test yet |
