# Financial Data Model — normative definitions

Status: **DRAFT v0.1 (Phase 2)**. This document is the single source of truth for what every financial term means.
`PRD.md`, `schema.md`, `API_CONTRACT.md`, code and tests must follow it. If a definition here is wrong, change it here
first, then everywhere else. Formula version: `fv1`.

Keywords **MUST / MUST NOT / SHOULD** are normative.

---

## 1. Scope dimensions

Every account belongs to exactly one **owner scope**:

| Scope | Meaning | Examples |
|---|---|---|
| `personal` | The person's own money | cash, bank, e-wallet, savings, credit card, loan, personal holdings |
| `business` | A business the user runs (optional module) | business bank/e-wallet |
| `trading` | A broker/exchange account (optional module) | forex/stock/crypto trading account |

Account **class**: `asset` or `liability`. A liability account (credit card, pay-later, loan) has a negative balance
when money is owed.

Two reporting lenses exist; every metric below states which one it uses:

- **Personal lens** (default): what the person earned, spent, owns and owes. Business and trading scopes are *outside*
  it and touch it only through *boundary transfers* (§6).
- **Total lens** (optional toggle): personal + business + trading accounts. Boundary transfers cancel out.

## 2. Money, currency, precision

1. Stored fiat amounts MUST use exact decimal (`numeric(20,2)`); quantities and unit prices for assets use
   `numeric(28,10)` / `numeric(20,8)`. Binary floating point (`double`, JS `number`) MUST NOT be used to store or sum
   money. Application code uses integer minor units or a decimal type and converts at the edge.
2. Amounts on a transaction are **positive**; direction comes from the kind and the leg (§4). Sign is applied only when
   computing balances.
3. Rounding: only at the boundaries that create fractions (FX conversion, percentage splits, price × quantity). Rule:
   round half away from zero to 2 decimals. Splits MUST distribute the remainder deterministically (largest remainder,
   tie → lowest id) so parts sum exactly to the whole. Sums are never rounded.
4. Each account has one `currency`. A transaction is in its account's currency. A cross-currency transfer MUST record
   `fx_rate`, `fx_rate_date`, `fx_source` and both amounts. Reports in the base currency use the stored rate for
   transactions, and the latest stored rate ≤ report date for balances (the difference is shown as **FX effect** in net
   worth change, never as income).
5. MVP: base currency IDR only; the columns exist so multi-currency is additive.

## 3. Time

- `effective_date` (the day the money moved, local date of the user's time zone) drives reports.
- `created_at`/`updated_at` are timestamps (UTC). Reports MUST NOT use `created_at`.
- Periods are calendar months in the user's time zone unless stated.

## 4. Transaction kinds and effects

A posted transaction has one `kind`. Each row is one **leg** in one account.

| Kind | Legs | Account balance | Personal income | Personal expense | Net worth (personal) | Notes |
|---|---|---|---|---|---|---|
| `income` | 1 (+) | + | **+** | – | + | External money received. Needs an `income_source`. |
| `expense` | 1 (−) | − | – | **+** | − | Spending. On a credit account it increases the debt. |
| `transfer` | 2 (−/+), same `transfer_group_id` | −A / +B | – | – | 0 | Same-scope, own accounts. §5. |
| `boundary_transfer` | 2, `purpose` required | −/+ | see §6 | see §6 | see §6 | Crosses personal/business/trading scope. |
| `refund` | 1 (+), `reverses_id` → an expense | + | – | **− (reduces net expense)** | + | Never income. §9. |
| `reversal` | 1, `reverses_id` → any posted txn | opposite of original | opposite | opposite | opposite | Bank/system error correction. §9. |
| `adjustment` | 1 | ± | – | – | ± | Reconciliation difference only, user-confirmed, labeled. §10. |
| `asset_purchase` | 1 cash leg (−) + asset lot | − (price + fees) | – | – | 0 at purchase | Exchange cash for an asset; fees capitalized into cost basis. §11. |
| `asset_sale` | 1 cash leg (+), reduces the lot | + proceeds | – | – | 0 at sale (value already counted) | Realized gain/loss is reported in "Investment returns", not income. §11. |
| `fee` (trading/investment) | 1 inside a trading/investment account | − | – | – | – (reduces trade/lot result) | Never a personal expense. §8, §11. |

Rules:
- Debt repayment: **principal** is a `transfer` to the liability account (balance moves toward zero). **Interest and
  fees** are `expense`. Principal is therefore never an expense.
- Buying an asset or funding a savings/investment account is `transfer`/`boundary_transfer`, not `expense` (§11).
- Spending charged to a credit/pay-later account is an `expense` on that account. The later payment from a bank account
  is a `transfer`; the expense is counted once.
- `kind` and amount sign semantics are enforced in the database (see schema.md); the UI cannot create an unpaired
  transfer.

## 5. Internal transfers (same scope)

1. A transfer is one logical event with **exactly two legs** sharing `transfer_group_id`: one outflow in account A, one
   inflow in account B, `A ≠ B`, same owner scope, both owned by the same user.
2. Same currency: leg amounts are equal. Cross-currency: amounts differ and `fx_*` fields are mandatory.
3. Both legs are created, edited, voided and imported **atomically**. Editing one leg alone is rejected.
4. A transfer MUST NOT change personal income, personal expense, savings rate numerator/denominator, or net worth (it
   may change FX effect).
5. Import: a bank-statement row whose counterparty is another own account is proposed as a transfer and matched with the
   opposite leg when present (same amount, ±3 days, different account). Unmatched candidates go to review; they are never
   silently recorded as income/expense.

## 6. Boundary transfers (personal ↔ business ↔ trading)

Movements across scopes are **not** "internal" at the person-versus-business lens, so each carries an explicit
`purpose`. Both legs are always recorded, atomically, in one transfer group.

| Direction | `purpose` | Personal lens | Total lens |
|---|---|---|---|
| personal → business | `owner_contribution` | Cash out, **not an expense**; adds to "Business capital contributed" (memo) | cancels |
| business → personal | `owner_withdrawal` | **Personal income** of source kind `business_distribution`, unless marked `return_of_capital` | cancels |
| personal → trading | `trading_deposit` | Cash out, **not an expense**, not P&L; increases the account's `capital_basis` | cancels |
| trading → personal | `trading_withdrawal` | Split into `capital_returned` (not income) and `profit_withdrawn` (**personal income**, kind `trading_profit`) | cancels |

Split rule for `trading_withdrawal` (default; the user may override and the stored split is final):
`profit_withdrawn = min(amount, withdrawable_profit)`; `capital_returned = amount − profit_withdrawn`.
`undistributed_realized_profit = Σ realized net P&L − Σ profit_withdrawn so far` (negative while realized losses exceed
withdrawn profit); `withdrawable_profit = max(0, undistributed_realized_profit)`. Unrealized profit is never withdrawable as
profit (principle 6).

Defaults differ by scope because conventions differ, but the mechanism (explicit purpose + stored split) is identical:
business withdrawals default to `owner_withdrawal` (distribution), trading withdrawals default to the split above.

Personal-lens savings rate treats contributions and deposits as money **kept** (not expensed), see §12.

## 7. Income model (multi-income)

An `income_source` has a `kind`: `salary`, `allowance`, `freelance`, `business_distribution`, `trading_profit`,
`investment_income`, `other`; plus flags `continues_without_work` (rental, royalties; used by §13) and `active`.

Income states for a source:

| State | Definition | Counts as income? | Counts in cash/balances? |
|---|---|---|---|
| **Expected** | Forecast (recurring rule, contract) | No | No |
| **Invoiced** | An invoice was issued (business module) | No | No |
| **Receivable** | Invoiced amount − payments received | No | No (memo line) |
| **Received** | A posted `income` (or income-classified boundary leg) in a personal account | **Yes** | Yes |

- Personal income is recognized on a **cash basis** (when received). This is a documented MVP simplification.
- Income concentration, stability and totals use **received** income only, trailing 12 months (fewer months → the metric
  shows its data coverage instead of extrapolating).
- Investment income is dividends/interest/rent-like cash received. Price gains are **not** income (§11).

## 8. Business model (optional)

Entities: business, client, project, invoice, invoice payment, business accounts.
All figures are **cash basis**, within the business scope:

- `business_revenue` = payments received for invoices (and other business receipts). An invoice itself creates a
  **receivable**, not revenue.
- `business_expense` = business expenses paid.
- `business_profit` = `business_revenue − business_expense` for the period. It excludes contributions, withdrawals,
  transfers between business accounts, and loan principal.
- `business_cash_flow` = Δ(Σ business account balances) = `profit + contributions − withdrawals ± boundary/other transfers`.
- Business revenue MUST NOT appear in personal income. Personal income arises only from `owner_withdrawal` (§6).
- Receivable balance of an invoice = amount − Σ payments; invoice status (`draft`, `sent`, `partially_paid`, `paid`,
  `overdue`, `void`) is **derived** from payments and dates, not stored independently of them. Overpayment is rejected.
- Net worth (personal lens) excludes business account balances and receivables by default; an optional line
  "Business capital (at cost)" = Σ contributions − Σ return-of-capital withdrawals may be shown (§12).

Simplifications: no accrual accounting, no inventory, no tax computation, no multi-entity consolidation.

## 9. Refunds, reversals, corrections

1. `refund` MUST reference the expense it reduces (`reverses_id`). Σ refunds ≤ original amount. It reduces **net
   expense** in the **refund's** period, in the original's category. It is never income.
2. `reversal` mirrors an erroneous transaction of any kind with opposite effects in the reversal's period; the original
   stays in history.
3. A posted transaction is corrected by editing with a revision record (`audit_logs`) or by voiding and re-entering.
   Voiding sets `status = voided`; voided rows are excluded from every total and balance and remain for audit.
   A transfer is voided as a pair. A transaction with live refunds/reversals cannot be voided until they are voided.
4. No path may "fix" a record by silently inserting a second, compensating record without a link (`reverses_id`).

## 10. Balances and reconciliation

- `balance(account, D) = opening_balance + Σ signed(leg)` over posted (non-voided) legs with `effective_date ≤ D` and
  `effective_date ≥ opening_date`.
- A **balance snapshot** (user-entered statement balance at a date) is compared with the computed balance. A non-zero
  difference creates a *proposed* `adjustment`; it is applied only after user confirmation and is displayed as
  "reconciliation difference", excluded from income/expense.
- Account reconciliation status: `unreconciled`, `reconciled(as of D)`, `difference(amount)`.
- `financial_snapshots` (monthly net worth, income, expense, savings rate) are **caches**: they MUST equal a fresh
  recomputation; a mismatch is a defect and the snapshot is rebuilt from records.

## 11. Assets, investments, valuation

- Asset record: class (`property`, `vehicle`, `gold`, `fund`, `stock`, `crypto`, `business_equity`, `other`),
  acquisition date, **cost basis** (cash paid + capitalized fees), quantity (optional), and **valuations**
  (`value`, `valuation_date`, `source` ∈ {manual, import, market}).
- Buying: `transfer`-like exchange cash → asset. Cash decreases by price + fees; asset cost basis = price + fees;
  net worth is unchanged at the moment of purchase; no expense.
- Value at date D = latest valuation with `valuation_date ≤ D`. An asset with **no** valuation is carried at cost and
  flagged "unvalued"; it is never silently dropped or silently marked up.
- Revaluation changes net worth (**unrealized gain/loss = value − cost basis**) and creates **no** income and no cash.
- Sale: proceeds credit a cash account (exchange, not income); **realized gain/loss = proceeds − fees − cost basis**
  (average-cost method in the MVP, documented), reported in "Investment returns", **not** in personal income.
- Rule of consistency: **price changes and sale gains of assets held in the personal scope are never income.**
  Gains become personal income only by crossing a boundary as `profit_withdrawn` (trading) or `owner_withdrawal`
  (business), §6.
- Fees: **fees never hit personal expenses.** Fees attach to the lot (capitalized into cost basis) or to the trade
  (reduce P&L). Bank fees charged on a *personal* bank account for the movement itself are personal expenses.

## 12. Net worth and cash-flow metrics (personal lens, `fv1`)

**Net worth at date D**

```
assets      = Σ balance(personal asset accounts, D)
            + Σ asset value(D)                         (personal-scope assets, §11)
            + Σ trading account equity(D)              (separate line, §13; includes unrealized, labeled)
liabilities = Σ −balance(personal liability accounts, D)
net_worth   = assets − liabilities
```

- Excluded by default (shown as memo lines): receivables, business capital, unvalued items' markup.
- A trading account's **equity** is shown as one line with its unrealized part labeled; the toggle "exclude unrealized"
  removes only the unrealized part.
- There is exactly **one** net worth definition. Manual net-worth inputs are not a second source: they become opening
  balances or asset valuations.
- Monthly snapshot = value of the definition at month end.

**Income / expense / savings (period P)**

```
income   = Σ received income legs in personal accounts       (incl. owner_withdrawal, profit_withdrawn, investment income)
expense  = Σ expense legs (personal)  −  Σ refunds linked to personal expenses
net_saving   = income − expense
savings_rate = net_saving / income        (unknown when income = 0; never 0 or ∞)
```

Contributions, deposits, principal repayments and asset purchases are **not expenses**, so they count as saved money in
`net_saving`. A memo "invested/allocated" = Σ boundary deposits/contributions + principal repayments + asset purchases
shows where it went.

**Emergency fund coverage** = `liquid_reserve / essential_monthly_expense` (months).
`liquid_reserve` = Σ balances of personal asset accounts flagged `liquid` − Σ goal allocations earmarked from them.
`essential_monthly_expense` per §13. Unknown if essential expenses are unknown.

**Debt metrics**: total debt = Σ −balance(liability accounts); debt service ratio = monthly (principal + interest) ÷
monthly income; weighted interest = Σ(balance × rate) ÷ Σ balance.

**Income concentration** = largest single source share of trailing-12-month received income (also HHI). **Stability** =
coefficient of variation of monthly received income, requires ≥ 6 months of data, otherwise "not enough data".

## 13. Trading model (optional)

- A `trading` scope account has `capital_basis`, `undistributed_realized_profit`, and an equity value.
- A **trade** = one position lifecycle in one instrument; **executions** are its fills (side, qty, price, time, fee).
  Matching is FIFO per instrument and account (MVP, documented).
- `realized_gross = Σ (exit − entry) × qty × direction` over matched quantity.
- `fees` = fees of matched executions (entry fees allocated pro rata by quantity) + account-level fees charged inside the
  trading account (financing/swap, withdrawal fee). All reduce the trading result.
- `realized_net = realized_gross − fees`.
- `unrealized_net` (open qty) = `(mark − avg_entry) × qty × direction − entry fees of the open qty`. Needs a `mark price`
  with a date; without one the position is "unmarked" and excluded from equity with a warning.
- **Equity** = `capital_basis + undistributed_realized_profit + unrealized_net`
  = `Σ deposits − Σ withdrawals + Σ realized_net + unrealized_net` (identical by construction; both are tested).
- Deposits/withdrawals are boundary transfers (§6), never P&L.
- Metrics, computed **only** from complete closed trades (entry+exit+fees known):
  win rate = wins ÷ (wins + losses), break-even excluded and disclosed; average win/loss; **expectancy** = win% × avg win
  − loss% × avg loss (net of fees); **risk/reward** only when a planned stop and target exist; **max drawdown** on the
  cumulative realized-net curve (peak-to-trough), deposits/withdrawals excluded.
- Incomplete trades are listed with the missing fields; metrics display "based on N of M trades".

## 14. Financial freedom engine (`fv1`)

Inputs the user can see and change: expense basis, passive-income offset, safe withdrawal rate (SWR), nominal return,
inflation, monthly contribution, investable-asset selection, horizon.

```
E            = monthly expense basis
               default "essential": trailing 6-month average (≥3 months) of personal expense in categories flagged
               essential, excluding transfers, one-offs flagged by the user, business expenses, net of refunds
               alternative "total": all personal expense. User override allowed; coverage (months of data) is shown.
P            = monthly passive offset: trailing-12-month average of received income from sources with
               continues_without_work = true. Investment income from the investable portfolio is EXCLUDED
               (it is part of the return assumption; counting it here would double count).
gap          = max(0, E − P)
FI_number    = 12 × gap / SWR                         (SWR default 4%; editable; shown with caveats)
investable   = Σ balances of accounts flagged investable + holdings value + trading equity (if the user includes it)
               NOT emergency fund, NOT goal-earmarked cash, NOT primary residence/vehicle
progress     = min(1, investable / FI_number)         (FI_number = 0 → "covered by passive income")
r_real       = (1 + r_nominal) / (1 + inflation) − 1  (not r − i)
m            = (1 + r_real)^(1/12) − 1                (monthly)
V_0 = investable;  V_{t+1} = V_t × (1 + m) + C        C = monthly contribution (default = max(0, trailing-6-month net_saving))
months_to_FI = min t ≥ 1 with V_t ≥ FI_number, t ≤ 600; otherwise "not reached within 50 years"
```

- Results are **today's money** (real terms). Output is always a **range** of three scenarios with their assumptions:

| Scenario | Return | Contribution | SWR |
|---|---|---|---|
| Conservative | nominal − 2 pp | × 0.8 | SWR − 0.5 pp |
| Base | as set | as set | as set |
| Optimistic | nominal + 2 pp | × 1.0 | SWR + 0.5 pp |

- The UI MUST show: "estimate, not a promise", the assumptions beside every number, and data coverage. It MUST NOT show
  a single "freedom date" as fact. The server stores `formula_version` with every saved result.

## 15. Imports, identity, duplicates

- Every import creates an `import_job` (source type, file hash, parser + version, time, counts) and `imported_records`
  (row number, normalized fields, status ∈ `parsed`, `duplicate_suspected`, `needs_review`, `rejected`, `accepted`,
  error code). A transaction created from an import carries `import_record_id` (traceable to batch and source).
- Idempotency: confirming a record uses a deterministic key (`user_id` + `import_job_id` + row hash). Re-confirming or
  re-importing the same file creates nothing new.
- Duplicate policy: an exact external reference match on the same account is a duplicate; otherwise equal
  amount/date/description is only **suspected** and goes to review. Nothing is deleted automatically.
- Parsers are pluggable per source format; unsupported or ambiguous rows are reported with a reason code, never guessed.
- Captured notifications use the same pipeline: identity of the *notification* is separate from the identity of the
  *financial transaction*; without a bank reference there is no financial identity and equal amounts are only flagged.
- Undo import voids every transaction of the batch (§9) in one database transaction.

## 16. Atomicity

Related writes MUST commit together: both legs of a transfer; a payment + invoice status basis; a trade execution + its
position update; an import confirmation + its transactions; a correction + its audit entry. API writes that move money
carry an idempotency key (`API_CONTRACT.md`).

## 17. Invariants (each MUST have an automated test)

| ID | Invariant |
|---|---|
| I-01 | Every transfer group has exactly two non-voided legs: opposite directions, different accounts, same scope and user. |
| I-02 | A same-scope transfer changes neither income, expense, nor net worth. |
| I-03 | `Σ balance(all personal asset accounts) − Σ owed(liability accounts)` changes only through income, expense, refund, reversal, adjustment, FX effect, boundary transfers and valuation changes. |
| I-04 | Refunds ≤ original expense; refund never increases income. |
| I-05 | Principal repayment is never an expense; interest is. |
| I-06 | An unpaid invoice adds nothing to income, revenue, or balances; Σ payments ≤ invoice amount. |
| I-07 | `business_profit = revenue − expense` and excludes contributions/withdrawals. |
| I-08 | Business revenue never enters personal income; only owner withdrawals do. |
| I-09 | Trading deposits/withdrawals never alter realized or unrealized P&L. |
| I-10 | `equity = capital_basis + undistributed_realized + unrealized = deposits − withdrawals + Σ realized_net + unrealized`. |
| I-11 | `profit_withdrawn ≤ withdrawable_profit`; unrealized profit is never withdrawable as profit. |
| I-12 | Fees reduce trade/lot results exactly once and are never also a personal expense. |
| I-13 | Revaluation changes net worth by `Δvalue` and changes cash and income by 0. |
| I-14 | Purchase of an asset leaves net worth unchanged at purchase. |
| I-15 | Voided rows are excluded from every total; voiding a transfer voids both legs. |
| I-16 | Recomputed snapshots equal stored snapshots. |
| I-17 | Re-importing or re-confirming the same record creates no new transaction. |
| I-18 | Splits sum exactly to the whole; no hidden rounding drift across 10,000 random splits. |
| I-19 | A user can never read or write another user's rows (database-level test with two users). |
| I-20 | Every transaction from an import references its `import_record_id`. |

## 18. Worked examples (test vectors, IDR)

| # | Scenario | Expected result |
|---|---|---|
| E1 | Transfer 500,000 Bank → E-wallet (Bank 10,000,000) | Bank 9,500,000; E-wallet +500,000; income 0; expense 0; net worth unchanged |
| E2 | Expense 300,000 Food; refund 100,000 | Net expense 200,000; income unchanged |
| E3 | Card spend 500,000; later pay 500,000 from bank | Expense 500,000 once; card −500,000 → 0; bank −500,000 at payment; net worth −500,000 at spend, unchanged at payment |
| E4 | Freelancer: invoice 5,000,000; paid 3,000,000; business expense 1,000,000; owner withdrawal 1,500,000 | Revenue 3,000,000; profit 2,000,000; receivable 2,000,000; business cash +500,000; personal income +1,500,000; personal net worth excludes receivable |
| E5 | Trading: deposit 10,000,000; closed trade gross +1,200,000, fees 100,000; open position unrealized +300,000; withdraw 3,000,000 | realized_net 1,100,000; equity before withdrawal 11,400,000; profit_withdrawn 1,100,000 (income); capital_returned 1,900,000; capital_basis 8,100,000; equity after 8,400,000 = 8,100,000 + 0 + 300,000 |
| E6 | Buy gold 5,000,000 cash; revalue 5,400,000; sell 5,400,000 | At buy: net worth unchanged, expense 0. Revalue: net worth +400,000, income 0, cash 0. Sale: cash +5,400,000, realized gain 400,000 (investment returns, not income) |
| E7 | E = 6,000,000; P = 1,000,000; SWR 4%; investable 300,000,000; return 8%; inflation 3%; C = 5,000,000 | gap 5,000,000; FI_number 1,500,000,000; progress 20%; r_real 4.8544%; m 0.3958%; base **145 months**; conservative (6%, C 4,000,000, SWR 3.5% → target 1,714,285,714) **227 months**; optimistic (10%, SWR 4.5% → target 1,333,333,333) **113 months** |

The E7 figures were computed with the formulas above in a scratch script; the unit tests for `fv1` MUST reproduce them
independently before they are treated as verified.

## 19. MVP accounting simplifications (explicit)

Cash basis for income and business figures; single-entry with paired transfer legs instead of a general ledger;
average-cost for asset sales; FIFO for trade matching; IDR as the only base currency in MVP; no tax, payroll, inventory,
accrual, or multi-entity consolidation; receivables and business capital are memo lines outside personal net worth.

## 20. Conflicts between this model and the current code (to resolve during implementation)

| ID | Current behavior (file) | Conflicts with | Resolution |
|---|---|---|---|
| C-01 | A transfer is an `expense` plus an `income` row both with category text `'Transfer'`, paired heuristically (`lib/feature/cashflow/ui/add_transaction_screen.dart` ~221–225; `cashflow_screen.dart` ~42–45; `journey.dart` `isTransfer`) | §5, I-01, I-02 | Introduce `transfer_group_id` + kind; migrate old pairs by deterministic matching, unmatched pairs go to review |
| C-02 | `saving` and `investment` transaction types do not change `cashPosition` or net worth (`journey.dart` `cashPosition`) | §4, §11, I-03, I-14 | Replace with transfers to savings/investment accounts or asset purchases |
| C-03 | Three net-worth sources: computed `netWorth()`, table `net_worth_snapshots`, table `net_worth_entries` (manual, non-negative `BIGINT`) | §12 (one definition) | One computed definition; the others become cache/opening data; `net_worth_entries` retired |
| C-04 | Refund reduces expense in `monthSummary` but not in `categorySpent` (`journey.dart`) | §9, I-04 | One shared net-expense function, linked refunds |
| C-05 | Freedom plan uses total net worth as the base, subtracts a static profile `passiveIncome` from essential expense while monthly saving also includes income, uses `return − inflation`, and `FreedomProfile.hashCode` omits fields (`journey.dart`) | §14 | Implement `fv1`; remove static profile numbers as the calculation basis |
| C-06 | Money is `double` in Dart, `numeric(18,2)` in newer migrations, `BIGINT` in the base `transactions` migration, minor-unit integers in the Android ledger | §2 | Decimal/minor-unit types; DB `numeric(20,2)`; one conversion layer |
| C-07 | Accounts ("pockets") exist only on the device (SharedPreferences) and are linked to transactions by a text prefix in `note` (`WalletStore.encodeNote`) | §1, §10, multi-device | Server `accounts` table; `account_id` column; note prefix migrated and removed |
| C-08 | Liabilities modeled twice: `debts` table and credit-type pockets | §4, §12 | Liabilities are accounts; `debts` data migrated to loan accounts |
| C-09 | `investments` stores quantity/avg/current price only; no trades, fees, realized P&L | §11, §13 | Holdings + valuations; trading journal module |
| C-10 | `transactions.income_type` ('fixed'/'side') and profile `income_type` use different vocabularies; no income sources | §7 | `income_sources` + `income_source_id` |
| C-11 | `ledger_transactions` (interim capture-sync table) is a parallel transaction model | §4 | Treat as staging; capture outputs flow into canonical `transactions`; table retired after migration |
| C-12 | Existing docs reference files/tests that no longer exist (`lib/features/…`, `test/risk_profile_test.dart`, `test/finance_database_test.mjs`) | Auditability | Mark verification claims stale; re-establish tests (FEATURE_STATUS.md) |
