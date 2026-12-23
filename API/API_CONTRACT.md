# API Contract

Status: **Phase 4 DRAFT v0.1**. Defines how clients talk to the backend for the core ledger, which operations exist,
what they accept and return, and how they fail. It is backed by code and tests; where a section is only a plan it
says **Planned**.

Related: `architecture/financial-data-model.md` (meaning of the data), `database/schema.md`, `database/RLS.md`.
Code: `lib/core/api/` (Dart models, requests, errors, money). Shared test data: `API/contract_vectors.json`.

**What "Implemented" means here:** the SQL exists and passed its tests on a disposable Postgres, and the Dart model or
request type exists with tests. It does **not** mean a screen calls it yet, and nothing has been applied to a real
Supabase project.

---

## 1. Transport (decision D-13)

| Kind of operation | Transport | Why |
|---|---|---|
| Reads and simple edits of user-owned rows | Supabase PostgREST tables/views via the client SDK, protected by RLS | RLS is the security boundary; no extra server to run |
| Money-moving or multi-row writes | **Database RPC** (`select public.fn(...)`), `security invoker`, idempotent | One database transaction; same rules for every client |
| AI, file import processing, data export, account deletion, anything needing secrets or long work | **Edge Functions** | Keys stay server-side; quotas and background work |

There is no separate application server and no Next.js layer (D-01). All clients (Android, iOS, web, desktop) use the
same operations.

## 2. Conventions

- **Auth:** the user's Supabase session JWT. The anon key identifies the project only. The service-role key is never
  in a client. A request without a session reaches no user data (`anon` has no grants on these tables or functions).
- **Format:** JSON, UTF-8. Names are `snake_case`. Ids are UUID strings.
- **Money:** an exact decimal. **Requests send a string** with at most two decimals and no exponent (`"1234.50"`).
  Responses are read exactly: a JSON number is accepted only if it is exactly representable in 1/100 units, otherwise
  the client treats it as an error. Floating point is never used for money. Range: 0.01 … 9,999,999,999,999.99.
- **Currency:** three upper-case letters, taken from the account; a request does not choose it.
- **Dates:** `YYYY-MM-DD`, the calendar day the user means in their own time zone. The server accepts
  1990-01-01 … (database date + 1 day); the extra day covers phones whose local date is ahead of the server's UTC date.
- **Timestamps:** ISO 8601 UTC.
- **Enums:** exact lower-case strings listed in §8. A response carrying an unknown enum value is rejected by the
  client rather than guessed; additional unknown *fields* are ignored.
- **Null vs unknown:** `null` means "not set"; it never means zero.
- **Versioning:** changes are additive. A breaking change gets a new function name (`create_transfer_v2`) and the old
  one stays until clients have moved; removals are announced in §12.

## 3. Idempotency

Every money-moving RPC takes `p_key uuid` (Edge Functions: header `Idempotency-Key`).

1. The client creates the key when the user confirms an action (`IdempotencyKey.generate()`), stores it with the pending
   request, and **reuses it for every retry of that same request**. A new action gets a new key.
2. Same key + same parameters → the first response is returned, nothing is written again (`create_transaction`,
   `create_transfer`, `void_transaction`).
3. Same key + different parameters or a different operation → `E_KEY_REUSED`. This protects against a bug that recycles keys.
4. A failed request does not consume the key: the whole call rolls back, including the key row.
5. Keys are kept 7 days (`purge_old_idempotency_keys`, service role, scheduled job — **the schedule is not created yet**).
6. `E_KEY_REQUIRED` if the key is missing.

Retry rule: after a network error or timeout, repeat the identical request with the same key. After any other error the
request must change before it is sent again.

## 4. Responses and pagination

- **RPC success:** a JSON object (see §7). **Reads:** rows with the documented columns.
- **Lists:** keyset pagination, newest first (`date desc, id desc`). Default page 50, maximum 100. The client sends the
  cursor of the last row it has; the next page is `date < d OR (date = d AND id < i)`. The cursor is opaque to callers
  (`Cursor.encode()/tryDecode()`); a cursor that is not ours is rejected, and the filter is built only from validated
  parts so a crafted cursor cannot inject filter syntax. Offsets are not used.
- **Consistency:** a list is a snapshot per request, not across pages; rows added between pages can appear on the first
  page of a later refresh, never twice on the same walk (keyset order is stable for an unchanged row).

## 5. Errors

### 5.1 Shape

- **Database RPC / triggers:** a Postgres error whose `DETAIL` is a stable code (`E_…`). PostgREST returns it as
  `{ "code": "<SQLSTATE>", "message": "…", "details": "E_…" }`. **Clients decide from `details`, never from `message`.**
  Messages are English and for developers; they are never shown to users or logged with user data.
- **Direct table writes:** no custom code; the client maps the violated constraint name (listed in
  `ApiError`) or, failing that, the SQLSTATE.
- **Edge Functions (Planned):** HTTP status plus
  `{ "error": { "code": "E_…", "message": "…", "request_id": "…", "details": {…}? } }`.
- The client turns a failure into `ApiError(code)`; UI text comes from the localisation key `api.error.<CODE>`.

### 5.2 Code catalog

`Source`: DB = raised by SQL (`detail`), C = from a constraint name, T = transport/client.
`Retry`: repeat the same request with the same key without asking the user. Everything else needs the user to change
something (or is a bug).

| Code | Source | Retry | Meaning |
|---|---|---|---|
| `E_UNAUTHENTICATED` | DB | no | No signed-in user; sign in again |
| `E_KEY_REQUIRED` | DB | no | Missing/invalid idempotency key |
| `E_KEY_REUSED` | DB | no | Key already used for a different request (client bug) |
| `E_KIND_UNSUPPORTED` | DB | no | Kind not allowed here (e.g. transfer via create_transaction) |
| `E_AMOUNT_INVALID` | DB, C | no | Not positive, more than 2 decimals, or too large |
| `E_DATE_OUT_OF_RANGE` | DB, C | no | Before 1990-01-01 or after tomorrow |
| `E_ACCOUNT_NOT_FOUND` | DB, C | no | Account missing, archived, or not the caller's (indistinguishable on purpose) |
| `E_SOURCE_ACCOUNT_NOT_FOUND` | DB | no | Transfer source account |
| `E_DEST_ACCOUNT_NOT_FOUND` | DB | no | Transfer destination account |
| `E_ORIGINAL_REQUIRED` | DB | no | Refund/reversal without an original |
| `E_ORIGINAL_NOT_FOUND` | DB | no | Original missing or not the caller's |
| `E_ORIGINAL_VOIDED` | DB | no | Original is voided |
| `E_LINK_NOT_ALLOWED` | DB | no | Only refunds/reversals may reference an original |
| `E_SOURCE_NOT_ALLOWED` | DB | no | Only income may have an income source |
| `E_DIRECTION_REQUIRED` | DB | no | Adjustment needs inflow/outflow |
| `E_TRANSFER_SAME_ACCOUNT` | DB | no | Source equals destination |
| `E_TRANSFER_SCOPE` | DB | no | Transfers across personal/business/trading are not supported yet |
| `E_TRANSFER_AMOUNT_MISMATCH` | DB | no | Same-currency legs must be equal |
| `E_TRANSFER_INVALID` | DB | no | Transfer structure broken (legs, owner, accounts, directions, status) |
| `E_FX_REQUIRED` | DB | no | Cross-currency transfer needs received amount + rate, date, source |
| `E_CURRENCY_MISMATCH` | DB | no | Currency differs from the account's / the original's |
| `E_REFUND_TARGET_INVALID` | DB | no | A refund must refer to an expense |
| `E_REVERSAL_INVALID` | DB | no | Reversal must oppose a non-reversal in the same account |
| `E_REFUND_EXCEEDS_ORIGINAL` | DB | no | Refunds + reversals would exceed the original amount |
| `E_TRANSACTION_NOT_FOUND` | DB | no | Transaction missing or not the caller's |
| `E_LEGACY_VOID` | DB | no | Legacy rows are deleted, not voided |
| `E_VOID_BLOCKED_BY_LINKS` | DB | no | Void the linked refunds/reversals first |
| `E_VOIDED_IMMUTABLE` | DB | no | A voided transaction cannot change |
| `E_IMMUTABLE` | DB | no | Kind, direction, links and owner cannot change |
| `E_ACCOUNT_LOCKED` | DB | no | Type/scope/currency cannot change once the account has transactions |
| `E_BATCH_TOO_LARGE` | DB | no | More than 50 accounts in one upload call (the client sends in batches of 50) |
| `E_ACCOUNT_INVALID` | DB | no | Account data failed validation (name, type, currency, opening balance) |
| `E_TEXT_TOO_LONG` | C | no | Category > 80 or note > 4000 characters |
| `E_STALE` | T | no | The row changed since it was read (revision mismatch); reload |
| `FORBIDDEN` | T | no | Row level security refused the write |
| `NOT_FOUND` | T | no | Nothing matched |
| `CONFLICT` | T | no | Unique violation |
| `INVALID_REFERENCE` | T | no | A referenced row does not exist for this user |
| `RULE_VIOLATION` | T | no | A database rule refused it (no more specific code) |
| `VALIDATION_FAILED` | T | no | Input rejected (no more specific code) |
| `RATE_LIMITED` | T | yes, after a delay | Too many requests |
| `NETWORK` | T | yes | No connection |
| `TIMEOUT` | T | yes | Request timed out (outcome unknown: reuse the same key) |
| `SERVER_ERROR` | T | yes | 5xx, deadlock/serialization failure |
| `UNKNOWN` | T | no | Anything else; report |

Tests: every `E_` code raised by the SQL is in `ApiErrorCode`, every one declared there is raised by SQL, the codes are
unique, and this table lists all of them (`test/api/api_contract_test.dart`).

## 6. Authorization, limits, privacy

- **Authorization:** row level security on every table (`database/RLS.md`). RPCs run as the caller. A foreign or missing id
  produces the same `…_NOT_FOUND` code, so ids cannot be probed through error codes (tested).
- **Rate limits:** AI calls: per-user daily quota in the existing `ai-proxy` (`ai_usage`). Core RPCs and import
  endpoints: **no application-level limit yet** — a token-bucket table or gateway rule is required before public launch
  (Phase 7); Supabase Auth limits apply to sign-in endpoints only.
- **Logging:** servers and clients log operation names, status codes and `request_id` only. Never amounts, notes,
  merchant names, tokens, file contents or raw notification text.
- **Payload limits:** `imported_records.normalized` ≤ 8000 characters; note ≤ 4000; category ≤ 80; batch RPCs ≤ 200 items
  (`sync_ledger_batch`); list page ≤ 100.

## 7. Operations

Legend — **DB**: SQL implemented and tested. **Models**: Dart types exist. **Client**: a Supabase-backed call exists
in the app (none yet for the new model). Existing = already in the project and unchanged.

### 7.1 Accounts and income sources — table access
| Operation | Call | DB | Models |
|---|---|---|---|
| List accounts with balance | `select` on view `account_balances` (columns: id, user_id, name, type, scope, currency, is_liability, is_liquid, is_investable, balance, opening_balance_known, opening_balance, opening_date, legacy_pocket_id) | ✔ | `LedgerAccount` (balance via `Money.fromJson`), `AccountsApi.listAccounts` |
| Create / rename / archive / change flags | `insert` / `update` on `accounts` (`archived_at`); a new account without a balance is stored with `opening_balance_known = false` | ✔ | `AccountDraft`, `AccountPatch`, `AccountsApi` (implemented by `SupabaseAccountsApi` over `PostgrestGateway`) |
| Delete | `delete` on `accounts` — refused while it has transactions (foreign key) | ✔ | — |
| Upload device accounts ("kantong") | RPC `upload_device_accounts(p_items)` — idempotent per `(user, legacy_pocket_id)`, ≤ 50 per call, per-item result `created` / `exists` / `rejected` (+ code); always personal scope; opening balance 0 with `opening_known = false` is stored as "not entered" | ✔ | `DeviceAccount`, `UploadResult` |
| Income sources CRUD | table `income_sources` | ✔ | `IncomeSource` |

Account `type`, `scope` and `currency` cannot change once it has transactions (`E_ACCOUNT_LOCKED`).

### 7.2 Transactions
| Operation | Call | DB | Models |
|---|---|---|---|
| List (paged, filtered) | `select` on `transactions` where `status = 'posted'` (optionally account/date range), order `date desc, id desc`, `limit` ≤ 100, cursor filter from §4 | ✔ | `LedgerTransaction`, `Cursor`, `Page` |
| Create income / expense / refund / reversal / adjustment | RPC `create_transaction` | ✔ | `CreateTransactionRequest` → `CreateTransactionResult` |
| Create transfer | RPC `create_transfer` | ✔ | `CreateTransferRequest` → `CreateTransferResult` |
| Void (transfers: both legs) | RPC `void_transaction` | ✔ | `VoidTransactionRequest` → `VoidResult` |
| Edit amount/date/category/note/account/income source | `update` on `transactions` filtered by `id` **and** `revision` | ✔ | `LedgerTransaction` |
| Edit a transfer | one `update` filtered by `transfer_group_id` setting the same amount on both legs (one statement = one transaction) | ✔ | — |

Rules a client must follow:
- **Edit with a revision check:** send `.eq('revision', expected)`. Zero rows updated means someone changed it → treat as
  `E_STALE`, reload, and let the user retry. Every update increments `revision`.
- **Kind, direction, links, owner, import record never change; voided rows never change.**
- **No hard delete** of new-model rows; use void. Legacy rows (`kind` null) keep using delete.
- A legacy row is *not* a `LedgerTransaction`; the existing `TransactionModel` keeps handling it until it is promoted.

### 7.3 Balances and reconciliation
| Operation | Call | DB | Models |
|---|---|---|---|
| Balance of one account on a date | RPC `account_balance(p_account, p_on)` | ✔ | `Money` |
| Record a statement balance | `insert` on `balance_snapshots` | ✔ | — |
| Difference vs. computed | RPC `reconciliation_difference(p_account, p_as_of)` | ✔ | `Money` |
| Resolve a difference | `create_transaction` with kind `adjustment` + direction (never counted as income/expense) | ✔ | request type |

### 7.4 Imports (traceability in place; processing Planned)
| Operation | Call | State |
|---|---|---|
| Create job, list jobs/records | tables `import_jobs`, `imported_records` | DB ✔ (no client yet) |
| Upload + parse a file | Edge Function `import-parse` (private bucket, size/type limits, adapter per format) | **Planned** |
| Confirm records into transactions (idempotent per record) | RPC `confirm_import_records` | **Planned** |
| Undo a batch (void its transactions) | RPC `undo_import_batch` | **Planned** |
| Existing importer | RPCs `import_transactions_v2`, `undo_import`, tables `import_batches`, `transaction_inbox` | Existing, unchanged |

### 7.5 Existing operations kept as they are
`save_finance_plan`, `complete_finance_activity` (server-side XP), `import_transactions`, `import_transactions_v2`,
`undo_import`, `sync_ledger_batch`, `purge_my_ledger` (capture-sync, optional), membership and web3 functions, Edge
Functions `ai-proxy`, `membership`, `web3-sync`. They are outside this contract revision.

### 7.6 Planned operations (modules not built)
| Operation | Intended call | Module |
|---|---|---|
| Net worth on a date, savings rate (partly), emergency fund, concentration | RPCs returning server-computed figures with `formula_version` | freedom/networth |
| **Cash-flow summary of a month (implemented, `20261016000000`)** | RPC `monthly_cashflow(p_month date)` → `{formula_version, month, income, expense, net_saving, savings_rate (null when income is 0), ledger_rows, legacy_rows, complete}`. Sums only ledger-model rows; legacy rows are counted in `legacy_rows`, never guessed. Client: `CashflowApi` / `SupabaseCashflowApi` (`lib/core/api/cashflow_api.dart`) | networth |
| **Own leaderboard rank (implemented, `20261016000000`)** | RPC `leaderboard_my_rank()` → `{rank, total_xp, players}`. The board itself is read from `leaderboard_entries` (not realtime; D-15) | gamification |
| Financial freedom plan and scenarios (`fv1`) | RPC with explicit assumption parameters; returns the three scenarios + assumptions + data coverage | freedom |
| Weekly review | RPC / scheduled job | gamification |
| Business and trading operations | RPCs per module (invoice payment, trade execution, boundary transfers) | business, trading |
| AI assistant | Edge Function `assistant` (JWT, quota, minimal context, proposals only) | assistant |
| Export all data, delete account | Edge Functions `export-data`, `delete-account` | profile |

## 8. Validation reference

Enforced by the database (authoritative) and mirrored by `validate()` on the client for fast feedback. The shared vectors
in `API/contract_vectors.json` are executed by both and must agree.

| Field | Rule | Code |
|---|---|---|
| `p_key` | UUID | `E_KEY_REQUIRED` |
| `amount`, `to_amount` | > 0, ≤ 2 decimals, < 10^13 | `E_AMOUNT_INVALID` |
| `date` | 1990-01-01 … database date + 1 | `E_DATE_OUT_OF_RANGE` |
| `kind` (create_transaction) | `income`, `expense`, `refund`, `reversal`, `adjustment` | `E_KIND_UNSUPPORTED` |
| `reverses` | required for refund/reversal, forbidden otherwise | `E_ORIGINAL_REQUIRED` / `E_LINK_NOT_ALLOWED` |
| `income_source` | only with `income` | `E_SOURCE_NOT_ALLOWED` |
| `direction` | `inflow`/`outflow`, required for adjustment | `E_DIRECTION_REQUIRED` |
| `category` | ≤ 80 chars (defaults to `Uncategorized`) | `E_TEXT_TOO_LONG` |
| `note` | ≤ 4000 chars | `E_TEXT_TOO_LONG` |
| transfer accounts | different, both the caller's, same scope | `E_TRANSFER_SAME_ACCOUNT`, `E_*_ACCOUNT_NOT_FOUND`, `E_TRANSFER_SCOPE` |
| cross-currency transfer | `to_amount`, `fx_rate` > 0, `fx_rate_date`, `fx_source` all present | `E_FX_REQUIRED` |
| refund | original is a posted expense, same currency, Σ(refunds+reversals) ≤ original | `E_REFUND_*`, `E_ORIGINAL_*` |

Enums: kind `income|expense|transfer|refund|reversal|adjustment`; direction (`type`) `income|expense`; status
`posted|voided`; account type `cash|bank|ewallet|savings|credit|loan|investment|trading|other`; scope
`personal|business|trading`; income-source kind `salary|allowance|freelance|business_distribution|trading_profit|investment_income|other`.

## 9. Examples (DEMO values)

```jsonc
// Transfer 500,000 from bank to e-wallet
POST rpc/create_transfer
{ "p_key": "5d7c…", "p_from": "a0000000-…-01", "p_to": "a0000000-…-02", "p_amount": "500000.00", "p_date": "2026-03-10" }
→ 200 { "transfer_group_id": "…", "out_id": "…", "in_id": "…" }

// Same request again with the same key → identical response, nothing written twice.
// Same key, amount "600000.00" → 400 { "code": "22023", "details": "E_KEY_REUSED", … }

// Refund 100,000 of a 300,000 expense
POST rpc/create_transaction
{ "p_key": "…", "p_account": "…", "p_kind": "refund", "p_amount": "100000.00", "p_date": "2026-03-10", "p_reverses": "<expense id>" }
→ 200 { "id": "…", "revision": 1 }
// A further 250,000 refund → 400 { "code": "23514", "details": "E_REFUND_EXCEEDS_ORIGINAL" }
```

## 10. Shared models

- **Dart (implemented):** `lib/core/api/` — `Money`, `ApiError`/`ApiErrorCode`, `LedgerAccount`, `IncomeSource`,
  `LedgerTransaction`, request types, `Cursor`/`Page`, and the abstract `LedgerApi` (contract only; the Supabase-backed
  implementation is written with the transactions module).
- **TypeScript:** not needed (no web client outside Flutter, D-01).
- **Source of truth for values:** the SQL (constraints, codes) and `API/contract_vectors.json`; Dart is checked against both by tests.

## 11. Tests that back this document

| What | Where | Result when last run (2026-10-23) |
|---|---|---|
| Money parsing/bounds/JSON, validators, vectors, error mapping + code parity with SQL, parameter names equal SQL signatures, strict models, cursor | `test/api/api_contract_test.dart` | 27 passed |
| Same vectors against the real SQL; stable code on every failure; no id probing | `supabase/tests/api_contract.test.mjs` | 11 passed |
| Underlying semantics, RLS, constraints, rollback | `supabase/tests/core_ledger.test.mjs`, `ledger_sync.test.mjs` | 53 + 21 passed |
| Accounts: unknown opening balance, idempotent device upload, per-user isolation, rollback (SQL) | `supabase/tests/accounts_upload.test.mjs` | 13 passed |
| Accounts: money text, pocket mapping, `SupabaseAccountsApi` against a fake gateway, error text, account screen | `test/accounts/*` | 47 passed |

Not tested: calls through a real PostgREST/Supabase (the SQL is called directly), Edge Functions (none built), concurrency
of simultaneous requests, rate limiting.

## 12. Change log and open items

- v0.1 (Phase 4): first contract; error codes added to the Phase 3 migration (which is not applied anywhere, so it was
  amended in place rather than adding a migration).
- v0.2 (M2): `upload_device_accounts`, `opening_balance_known`, two new codes (`E_BATCH_TOO_LARGE`, `E_ACCOUNT_INVALID`); `AccountsApi` split from `LedgerApi`.
- v0.3 (2026-11-01): `monthly_cashflow`, `leaderboard_my_rank` added; `seed_daily_financial_todos` now acts only for the caller (security fix). See `architecture/scale-and-reliability.md`.
- Open: confirm the PostgREST error shape (`details` carries Postgres DETAIL) against a real project; decide where the
  `import-parse` Edge Function stores uploads and for how long (D-05); add rate limiting; create the retention schedule
  for idempotency keys; write the Supabase-backed `LedgerApi`.
