# Personal Financial Freedom OS — Product Requirements Document

Status: **DRAFT v0.1 for review** (Phase 1). Nothing in this document is implemented merely because it is written here;
implementation status lives in `implementation/FEATURE_STATUS.md`.

Normative companions: `architecture/architecture.md` (how), `architecture/financial-data-model.md` (what every financial
term means). Where this PRD and the financial data model disagree on a definition, **the data model wins** and this PRD
must be corrected.

---

## 1. Vision

Help people understand their financial condition, manage several income sources, build healthy money habits and work
toward financial freedom, without assuming they are traders, entrepreneurs or high earners.

The core product is **personal finance**. Freelance/business and trading/investment are **optional modules** that are
discovered progressively and never required for the core to be useful.

## 2. Personas

| ID | Persona | Typical situation | What they need first |
|---|---|---|---|
| P1 | Student | Allowance plus occasional side income | Simple tracking, a small budget, a first savings goal |
| P2 | Employee | Fixed monthly salary, recurring bills | Cash flow clarity, savings rate, emergency fund |
| P3 | Freelancer | Irregular client payments, invoices | Receivables vs cash received, income smoothing, tax-free reserve awareness |
| P4 | Entrepreneur | Business cash flow, owner draws | Business vs personal separation, profit, withdrawals |
| P5 | Trader | Trading account(s), fees, risk | Realized vs unrealized P&L, drawdown, journal |
| P6 | Investor | Holdings, long horizon | Allocation, cost basis, valuation trend |
| P7 | Multi-income user | Any combination of the above | One consolidated view that stays truthful |

Most users start as P1/P2. Modules for P3–P6 appear only when the user opts in (see §6).

## 3. Product principles → requirements

Every principle below is a **release gate**, traceable to a data-model invariant (`financial-data-model.md` §12).

| # | Principle | Requirement ID |
|---|---|---|
| 1 | Multiple income sources and profiles per user | REQ-INC-01 |
| 2 | One consolidated dashboard | REQ-DASH-01 |
| 3 | Personal and business stay distinguishable | REQ-BIZ-01 |
| 4 | Internal transfers are never income or expense | REQ-TXN-02 |
| 5 | Business revenue is not automatically personal income | REQ-BIZ-02 |
| 6 | Unrealized trading P&L is not realized cash | REQ-TRD-02 |
| 7 | Deterministic, testable, auditable calculations | REQ-CALC-01 |
| 8 | AI never changes confirmed records without authorization | REQ-AI-01 |
| 9 | Users can correct imported/AI-categorized records | REQ-TXN-05 |
| 10 | Useful without trading or business modules | REQ-ONB-02 |
| 11 | Gamification rewards healthy behavior, not risk | REQ-GAM-01 |
| 12 | Projections disclose assumptions; no guaranteed dates | REQ-FF-02 |

## 4. User journeys (summary)

1. **First run (P1/P2):** short goal question → optional income/balance → first account → first transaction in under
   60 seconds → dashboard with honest empty states. Unknown answers can be skipped.
2. **Daily capture:** quick-add (amount, account, category) → saved → dashboard updates. Imports and receipt/notification
   capture land in a **review queue**; nothing ambiguous becomes a confirmed record silently.
3. **Move money between own accounts:** one "Transfer" action creates both legs atomically; it never appears as income
   or expense (REQ-TXN-02).
4. **Add a second income source:** create a source ("Freelance – Client A") → record expected/invoiced/received states
   separately → see concentration and stability.
5. **Weekly review:** a 2-minute screen showing facts (recorded), estimates (clearly labeled) and 1–3 suggested actions.
6. **Opt in to business (P3/P4):** enable module → create business → record contributions/withdrawals/invoices.
7. **Opt in to trading (P5):** enable module → add trading account → fund via transfer → log trades → see realized and
   unrealized P&L separately.
8. **Financial freedom check:** review expense basis and assumptions → see target, progress and a range of scenarios,
   never a promised date.
9. **Leave:** export all data; delete the account and data (REQ-SEC-04).

## 5. Requirements and acceptance criteria

Format: *Given / When / Then*. Each criterion must map to an automated test before the module is called complete.

### 5.1 Authentication and profile (REQ-AUTH)
- REQ-AUTH-01 Register, log in, log out, session refresh; password recovery.
  *Given a valid session expires, When the app resumes, Then it refreshes or returns to login without data loss.*
- REQ-AUTH-02 Preferences: base currency, locale, week start, time zone.
- REQ-AUTH-03 Account deletion and data export (see REQ-SEC-04).

### 5.2 Onboarding (REQ-ONB)
- REQ-ONB-01 Collect only: primary goal, income profile, initial balances, known regular income/expenses, savings
  targets, known assets/liabilities. Every field skippable. *Unknown is stored as unknown, not as zero.*
- REQ-ONB-02 The core is fully usable without ever enabling business or trading modules.

### 5.3 Personal finance (REQ-TXN, REQ-ACC, REQ-BUD, REQ-GOAL)
- REQ-ACC-01 Accounts have a type (cash, bank, e-wallet, savings, credit, loan, investment, trading, other), an owner scope (personal, business, trading),
  a currency and an opening balance with an as-of date.
- REQ-TXN-01 Quick manual entry: income, expense, transfer.
- REQ-TXN-02 **Transfers:** *Given accounts A and B owned by the user, When a transfer of X is recorded, Then A decreases
  by X, B increases by X, consolidated income and expense are unchanged, and the two legs cannot be edited or deleted
  independently.*
- REQ-TXN-03 Refunds link to the original expense; a refund reduces net expense and is not income.
- REQ-TXN-04 Search and filter by date, account, category, tag, amount, status.
- REQ-TXN-05 Every imported or AI-categorized record can be corrected; corrections are remembered per merchant (opt-out).
- REQ-BUD-01 Monthly budgets per category with actual-vs-budget.
- REQ-GOAL-01 Goals with target, optional date, and **allocations** that are not expenses.
- Recurring transactions generate *proposed* entries the user confirms, unless the user sets auto-confirm for that rule.

### 5.4 Transaction capture (REQ-CAP)
- REQ-CAP-01 Supported inputs: manual, CSV/spreadsheet/PDF text import for **supported formats only**, receipt OCR,
  notification capture (Android, opt-in), AI-assisted categorization suggestions.
- REQ-CAP-02 Duplicate detection never deletes silently: suspected duplicates are flagged for review.
- REQ-CAP-03 Every imported record is traceable to its import batch and source; unsupported or ambiguous rows are
  reported, never guessed.
- REQ-CAP-04 Undo an import batch.

### 5.5 Multi-income (REQ-INC)
- REQ-INC-01 Any number of income sources of kinds: salary, allowance, freelance, business distribution, trading
  withdrawal (profit portion), investment income, other.
- REQ-INC-02 Distinguish **expected, invoiced, received** (and receivable balance). Only *received* is income in cash
  reporting.
- REQ-INC-03 Concentration (largest source share) and stability (variation) are shown with their period and formula.

### 5.6 Freelance and business, optional (REQ-BIZ)
- REQ-BIZ-01 Business accounts/records are separate from personal ones; consolidated views label them.
- REQ-BIZ-02 Business revenue ≠ business profit ≠ personal income. Personal income arises only from an **owner
  withdrawal/distribution** received into a personal account.
- REQ-BIZ-03 Clients, projects, invoices, payments, receivables, business income/expense, contributions, withdrawals.
- Out of scope: tax filing, payroll, inventory, double-entry general ledger, multi-entity consolidation.

### 5.7 Trading journal, optional (REQ-TRD)
- REQ-TRD-01 Trading accounts, instruments, trades (entries/exits, size, fees), strategy tags, notes, CSV import.
- REQ-TRD-02 Realized P&L (net of fees) and unrealized P&L are always shown separately; unrealized is never cash.
- REQ-TRD-03 Metrics (win rate, risk/reward, expectancy, drawdown) are computed only from complete records; missing
  fields are listed and the metric is marked "incomplete" instead of being estimated.
- REQ-TRD-04 Funding and withdrawing a trading account are transfers, not P&L.

### 5.8 Investments and assets (REQ-AST)
- REQ-AST-01 Assets with class, acquisition cost, valuation (value + date + source).
- REQ-AST-02 Buying an asset is cash → asset, not an expense. Revaluation changes net worth only.
- REQ-AST-03 Realized gain/loss on sale; investment income recorded as income.

### 5.9 Financial freedom engine (REQ-FF)
- REQ-FF-01 Income vs expenses, savings rate, emergency-fund months, debt metrics, net worth, income concentration,
  goal progress, financial-independence target.
- REQ-FF-02 The user can review and change: expense basis, withdrawal rate, return, inflation, horizon. Output is a
  **range of scenarios** with assumptions printed next to every number and the wording "estimate".
- REQ-FF-03 All formulas are versioned (`formula_version`) and covered by tests with worked examples.

### 5.10 Dashboard and gamification (REQ-DASH, REQ-GAM)
- REQ-DASH-01 Overview: net worth, this month's income/expense/savings rate, recent transactions, trends, goals,
  weekly review, next actions.
- REQ-GAM-01 XP/achievements reward logging, reviewing, saving consistency, budget adherence, emergency-fund progress,
  learning. They never reward trading profit, trade count or leverage. XP is awarded by the server, once per
  source event.

### 5.11 AI assistant (REQ-AI)
- REQ-AI-01 May explain, summarize, flag anomalies, suggest. May not create, edit or delete confirmed records without an
  explicit user confirmation in the UI.
- REQ-AI-02 Answers cite the period and records used, separate facts from estimates, ask when data is ambiguous, never
  promise returns or freedom dates.
- REQ-AI-03 AI calls are rate-limited server-side, never receive more data than needed, and never replace calculations.

### 5.12 Security and privacy (REQ-SEC)
- REQ-SEC-01 Cross-user access is blocked in the database (RLS), not only in the UI.
- REQ-SEC-02 No service-role key in any client.
- REQ-SEC-03 Uploaded statements/receipts are private, size/type-limited and deleted per retention policy.
- REQ-SEC-04 Export (machine-readable) and account deletion that removes user data; backups expire per policy.

## 6. MVP boundary

| In MVP | Not in MVP (later, optional) | Explicitly excluded |
|---|---|---|
| Auth, profile, onboarding | Business/freelance module (invoices, receivables) | Full double-entry accounting, tax, payroll |
| Accounts, transactions, transfers, refunds, categories, budgets, goals | Trading journal and broker CSV import | Automated trading, order execution |
| Manual entry, CSV/XLS/PDF-text import (supported formats), receipt OCR, Android notification capture | Investment/asset tracking with valuations | Financial product recommendations |
| Multi-income sources (received income) | Invoiced/expected income and receivables | Universal bank connectivity (no API assumed) |
| Dashboard, net worth (cash, bank, debts, manual assets), savings rate, emergency fund | Asset valuation history, portfolio allocation | Guaranteed projections |
| Financial freedom target + scenarios | AI assistant beyond categorization/summaries | Public leaderboards, gacha, random rewards |
| Server-side XP, weekly review, habits | Flutter web and desktop builds polished beyond "works" | Multi-user/household sharing |

Sequence of implementation follows the master workflow (auth → onboarding/accounts → transactions/transfers → dashboard/goals →
import → multi-income → freedom → gamification → business → trading/investment → AI).

## 7. Success metrics (to be baselined, not promised)

Time to first recorded transaction; share of users who record ≥3 transactions in week 1; weekly-review completion; share
of imported records corrected; reconciliation mismatches reported per 1,000 users (target: 0). **Not** KPIs: trade count,
spending frequency, risk taken.

## 8. Assumptions and open decisions

See `architecture/architecture.md` §13 (decision log). Product-level open items:

- **D-01** Decided: one Flutter codebase for Android (first), iOS, web and desktop. There is no Next.js app; the master prompt's Next.js requirement is superseded.
- **D-02** Decided: on-device capture stays local; cloud and web require an account.
- **D-03** Decided: the brand is **"Daily Rank"**. Package id `life_rank`, application id `com.kavushion.liferank` and the visible label "kavushion" still differ and must be aligned in an explicit, reviewed change (renaming the application id affects installed upgrades and publishing).
- **D-04** Base currency scope for MVP (IDR only, multi-currency later).
- **D-05** Region/legal review for financial wording and data export obligations.

## 9. Risks

Wrong totals through double counting (transfers, refunds, loans); users abandoning because of heavy setup; scope creep into
accounting; AI overreach; sensitive data exposure through logs, uploads or analytics. Mitigations are the invariants
and tests in `financial-data-model.md` §12 and the security rules in `architecture.md` §8.
