# Masroofy — MVP PRD

**Personal Finance, Simplified.**
Product Requirements Document · Version 1.0 · December 2026

| Document field | Value |
| --- | --- |
| Product | Masroofy |
| Version | 1.0 |
| Platform | Flutter — Android first |
| Architecture | Local First |
| Currency | EGP only |
| MVP Features | 6 |
| Authentication | Not included |
| Cloud Sync | Not included |

## 1. Product Overview

### 1.1 Product Vision
Masroofy is a simple personal finance management application that helps users understand their financial situation, track their income and expenses, manage recurring obligations, and know how much money they can safely spend.

The application focuses on simplicity and clarity rather than complex accounting operations.

### 1.2 Core Product Principle — The 5-Second Rule
A user should be able to understand their financial situation within five seconds of opening the application.

The user should immediately know:
- How much money they currently have.
- How much of that money is available to spend.
- What financial obligations are still pending.
- How much they can approximately spend per day.

### 1.3 Product Goals
- Make income and expense tracking easy.
- Provide an accurate current wallet balance.
- Help users account for upcoming fixed expenses.
- Calculate a realistic Safe to Spend amount.
- Organize finances into budget cycles.
- Keep the application simple and fast.

### 1.4 Non-Goals
The MVP will not include:
- Bank account integration.
- Online payments or transfers.
- Debt management.
- Savings goals.
- Multi-currency support.
- Cloud synchronization.
- User accounts or authentication.
- AI financial recommendations.
- PDF or Excel reports.
- Advanced financial analytics.

## 2. Target Users
Individuals who want to manage their personal money without using complicated accounting applications.

Typical users: university students, employees receiving monthly salaries, freelancers with variable income, individuals managing recurring monthly expenses.

### 2.1 Main User Problems

| Problem | Masroofy Solution |
| --- | --- |
| Not knowing current balance | Wallet Balance |
| Spending without considering upcoming bills | Safe to Spend |
| Forgetting recurring expenses | Fixed Expenses |
| Losing track of daily transactions | Transactions |
| Difficulty understanding monthly spending | Financial Dashboard |
| Mixing financial periods | Budget Cycles |

## 3. MVP Scope
The MVP consists of six core features:
1. **Budget Cycle** — organize financial activity into a single active budget cycle.
2. **Income Management** — record income from multiple sources.
3. **Expense Management** — track variable expenses and recurring fixed expenses.
4. **Wallet & Balance** — calculate the user's current available wallet balance.
5. **Financial Dashboard** — present the most important financial information.
6. **Safe to Spend** — calculate available spending capacity after pending obligations.

## 4. Application Structure & Navigation
Three main navigation destinations:

**Home — Dashboard**
- Wallet Balance
- Safe to Spend
- Daily Spending Indicator
- Cycle Date Area (editable for first cycle while `dates_locked = false`) & Historical Cycles access
- Add Income / Add Expense (disabled during a no-active-cycle gap)
- Pending Fixed Expenses
- Expense Summary (simple category breakdown with totals and percentages)

**Transactions**
- Includes all transaction types: `opening_balance`, `income`, `carried_balance`, `variable_expense`, `fixed_payment`
- Simple filters: `All`, `Income` (earned income only), `Expenses`
- Chronological transaction list (`fixed_payment` displays linked `fixed_occurrence` name and category)
- Transaction details
- Edit and delete actions

**Fixed Expenses**
- Recurring expense templates
- Current cycle obligations
- Payment status
- Edit, disable, or delete (when unused) templates

Additional screens (onboarding, forms, transaction details, historical cycles) are supporting screens, not main navigation destinations. (`Settings` and minimum daily spending preference are deferred beyond MVP.)

## 5. Functional Requirements

### FR-01 — Budget Cycle Management
The application organizes transactions into budget cycles. Only one cycle can be active at a time.

**FR-01.1 — First Cycle Creation**
- The user chooses both the start date and end date of the first cycle; `start_date` cannot be in the future (`start_date <= local_today`).
- The application prefills the end date with the last day of the selected `start_date`'s calendar month, keeping it editable following cycle date rules.
- The selected end date is inclusive; the cycle expires at 00:00 on the following day.
- The application creates the first cycle after confirmation.

**FR-01.2 — Cycle Date Rules**
- First-cycle start and end dates can be modified from the Dashboard cycle date area before any financial transaction has ever been recorded (`dates_locked = false`).
- Creating the first financial transaction permanently locks the first cycle's start and end dates; deleting that transaction later does not unlock the dates.
- Start date must be earlier than or equal to end date.

**FR-01.3 — Active Cycle**
- Only one cycle can be active.
- Every financial transaction must belong to the active cycle.
- Budget cycles progress according to their scheduled dates, independently of whether the user opens the app.
- The end date is inclusive: a cycle remains active throughout the entire end date.
- A cycle expires automatically at 00:00 on the day immediately following its end date.
- The application must detect cycle expiration and skipped periods when opened or resumed.

**FR-01.4 — Automatic Cycle Transition & Next Cycle Creation**
When a cycle expires (at 00:00 on the day immediately following its end date):
- No manual cycle-closing confirmation or Cycle Closing screen is required.
- The expired cycle is closed automatically and becomes read-only (preventing new transactions from being added to it).
- Closing executes at most once per cycle.
- Previous cycle balances are never automatically carried forward.
- All subsequent cycles must align with calendar months:
  - Each new cycle starts on the first day of the next calendar month.
  - Each cycle ends on the last day of that same calendar month.
  - February automatically uses 28 or 29 days depending on the year.
  - Do not use a fixed 30-day duration.
  - Do not carry forward custom start/end dates from the first cycle.
- Active fixed-expense templates generate fresh occurrences for the new active cycle.
- **No-Active-Cycle Gap:** If the first cycle ends before the end of its calendar month (e.g., `Dec 15–Dec 20`), no active cycle exists between its expiration (`Dec 21`) and the first day of the next calendar month (`Jan 1`). During this gap, the Dashboard displays the next cycle start date, disables financial transaction creation, and does not calculate an active-cycle `DailyAverage`.

Example progression:
- First cycle: December 15–December 20.
- Next cycle: January 1–January 31.
- Next cycle: February 1–February 28 (or February 29 in a leap year).

**FR-01.5 — Skipped Cycles & Returning After an Absence**
If the user does not open the app during one or more complete budget cycles:
- Those missed months are considered Skipped.
- The application must not create actual cycle records or financial transactions (income, expense, or fixed-expense occurrences) for skipped months.
- Fixed-expense obligations for skipped months are ignored and must not accumulate.
- There is no automatic balance carry-forward.
- Fixed-expense templates remain active and generate occurrences in the next active cycle when the user returns.

**Returning After an Absence Example:**
- January: last active cycle.
- February and March: user does not open the app.
- April: user returns.
- February and March are considered Skipped.
- April 1–April 30 becomes the current active cycle.
- Only April's fixed-expense occurrences are generated; no February or March obligations are accumulated.

**FR-01.6 — Historical Cycles**
- Closed cycles are read-only.
- Users access historical cycles from the Dashboard and view previous cycle summaries and read-only transactions.
- Previous transactions cannot be modified or deleted.

### FR-02 — Income Management

**FR-02.1 — Income Sources**
- Seeded default income sources: `Salary`, `Freelance`, `Allowance`, `Gift`, `Other`.
- Users can create, rename, and archive (`is_archived`) income sources (default seeded sources follow the same rules).
- Archiving hides a source from new transaction pickers while keeping historical records readable.
- Permanent deletion is allowed only if the source has never been referenced; referenced sources cannot be deleted.
- Users can select an existing active source when adding income or create a new source directly from the income form.

**FR-02.2 — Add Income**

| Field | Requirement |
| --- | --- |
| Amount | Required, `> 0`, up to 2 decimal places (stored in integer piastres; trailing `.00` hidden in display) |
| Source | Required |
| Date | Required, defaults to today; must satisfy `active_cycle.start_date <= date <= MIN(active_cycle.end_date, local_today)` via injected `Clock` |
| Note | Optional |

**FR-02.3 — Income Behavior**
- Adding income increases Wallet Balance.
- Income is included in the current cycle.
- Multiple income transactions can use the same source.
- Income amounts may vary between cycles.

**FR-02.4 — Opening Balance**
During initial setup the user enters their existing money.
- If the entered amount is `0 EGP`, no Opening Balance transaction is created (zero is treated as no opening balance record).
- If greater than `0`, it is recorded as Opening Balance, increases Wallet Balance, and is not included in earned income analytics.
- The Opening Balance transaction can be edited or deleted while its first cycle is active; closed cycles remain read-only.

**FR-02.5 — Carried Balance**
- Carry-forward is a separate incoming transaction in the current cycle.
- The user may manually add an amount and classify it as Carried Balance.
- It increases the current cycle's Wallet Balance.
- It is distinguishable from regular earned income (not included in earned income analytics).
- The application must never automatically carry forward a previous cycle's balance.

**FR-02.6 — Editing and Deleting**
Income transactions can be edited or deleted while their cycle is active. After cycle closure, they become immutable.

### FR-03 — Expense Management
Expense Management consists of Variable Expenses and Fixed Expenses.

#### FR-03.1 — Variable Expenses
Users can record irregular daily expenses.

| Field | Requirement |
| --- | --- |
| Amount | Required, `> 0`, up to 2 decimal places (stored in integer piastres; trailing `.00` hidden in display) |
| Category | Required |
| Date | Required, defaults to today; must satisfy `active_cycle.start_date <= date <= MIN(active_cycle.end_date, local_today)` via injected `Clock` |
| Description | Optional |

Behavior:
- Adding an expense decreases Wallet Balance.
- It increases the cycle's total expenses.
- It affects Safe to Spend.
- Transactions can be edited or deleted before cycle closure.

#### FR-03.2 — Expense Categories
- Seeded default expense categories: `Food`, `Transportation`, `Shopping`, `Entertainment`, `Education`, `Health`, `Bills`, `Other`.
- Users can create, rename, and archive (`is_archived`) categories (default seeded categories follow the same rules).
- Archiving hides a category from new transaction and template pickers; existing active fixed templates referencing an archived category continue generating occurrences, and historical records remain readable.
- Permanent deletion is allowed only if the category has never been referenced (by `transactions`, `fixed_templates`, or `fixed_occurrences`).
- Each expense belongs to one category, used for dashboard summaries.

#### FR-03.3 — Fixed Expense Templates

| Field | Requirement |
| --- | --- |
| Name | Required |
| Default Amount | Required, strictly greater than zero (`> 0`; zero-value templates are invalid) |
| Category | Required |
| Due Day (`1–31`) | Optional |
| Is Active | Boolean |

Examples: Rent, Internet, Mobile package, Subscriptions, Electricity.

#### FR-03.4 — Fixed Expense Generation
- Active templates generate an obligation for every new cycle.
- Disabled templates do not generate new obligations.
- Existing cycle records must not change when a template is edited.
- Users can edit or disable templates at any time.
- Editing a template affects future generated obligations, not existing ones.
- Creating a new template or re-enabling a disabled template during an active cycle must not generate an occurrence in the current cycle (no retroactive occurrence generation); both start generating occurrences from the next active cycle.
- A fixed expense template can be permanently deleted only if it has never generated any `fixed_occurrences`. If it has generated at least one occurrence, permanent deletion is not allowed and the user can only disable it (`is_active = false`), preserving all historical occurrences and their related payment transactions.
- When a template specifies an optional `due_day` (`1–31`):
  - The template's original `due_day` is preserved and never modified when generating occurrences.
  - Each occurrence's `due_date` is calculated independently for its cycle.
  - If `due_day` exceeds the number of days in the target month, `due_date` is clamped to that month's last day (e.g., `due_day` `31` in February becomes February `28` or `29` in a leap year).
  - For the custom first cycle only: if the calculated due date falls outside `[start_date, end_date]`, the occurrence uses the cycle's `end_date` as its `due_date`.

#### FR-03.5 — Fixed Expense Statuses

| Status | Meaning |
| --- | --- |
| Paid | `total_paid >= expected_amount` (`remaining = 0`) |
| Pending | `total_paid < expected_amount` (unpaid or partial payment) |
| Skip | The user will not pay this obligation during this cycle |

#### FR-03.6 — Partial Payments & Overpayment
Example: expected 1,000 EGP; paid 700 EGP; remaining 300 EGP.

The application must:
- Deduct only 700 EGP from Wallet Balance.
- Keep 300 EGP as `Pending`.
- Include the remaining 300 EGP in Pending Obligations.
- **Overpayment:** Overpayment (`total_paid > expected_amount`) is allowed. The full payment is recorded in `transactions`, `remaining` is floored at `0`, and the occurrence status becomes `Paid`.

#### FR-03.7 — Skip & Un-Skip
When the user skips an expense:
- Its unpaid remainder is removed from Pending Obligations.
- Prior partial payments (if any) remain in `transactions` and keep their Wallet Balance impact; no new wallet deduction is made.
- The expense is marked as `Skipped` for the current cycle.
- The original template remains available for future cycles.
- **Un-skip:** Users can un-skip a `Skipped` occurrence during an active cycle, restoring its status to `Pending` or `Paid` based on `total_paid` vs. `expected_amount`.

#### FR-03.8 — Payment Recording, Editing & Deleting
When a fixed expense is paid, the application records the actual amount paid and the payment date (bounded to `[active_cycle.start_date, MIN(active_cycle.end_date, local_today)]`), updates the remaining amount, Wallet Balance, and Safe to Spend. Individual `fixed_payment` transactions can be edited or deleted while the cycle is active, atomically recalculating occurrence totals and synchronizing status (`Pending` ↔ `Paid`).

#### FR-03.9 — Cycle Expiration & Future Obligations
At cycle expiration:
- Unpaid fixed expenses are not carried forward as debts.
- They remain in the closed cycle.
- Active templates generate fresh obligations in the next active cycle (ignoring any skipped cycles).
- The user can modify the next cycle's expected amount if necessary.

### FR-04 — Wallet & Balance
The Wallet represents the actual money available to the user.

**FR-04.1 — Wallet Calculation**

```
WalletBalance = OpeningBalance + Income + CarriedBalance - PaidExpenses
```

- Opening Balance is the initial money entered by the user (`> 0` EGP).
- Income represents earned income.
- Carried Balance represents manually recorded carry-forward money.
- Paid Expenses represents actual payments.
- **Negative Wallet Balance:** `WalletBalance` may become negative; real financial transactions are never blocked due to insufficient balance.

**FR-04.2 — Pending Expenses**
Pending fixed expenses do not reduce Wallet Balance. They only reduce Safe to Spend.

**FR-04.3 — Data Consistency**
- Wallet Balance must update after every financial transaction.
- Editing or deleting a transaction must update calculations.
- Financial calculations must be independent of UI components.
- The application must avoid storing duplicated mutable balance values.

### FR-05 — Financial Dashboard

**FR-05.1 — Main Balance** — Display Wallet Balance, Safe to Spend, and current budget cycle dates. Safe to Spend must be visually prominent.

**FR-05.2 — Quick Actions** — Add Income; Add Expense.

**FR-05.3 — Pending Obligations** — Display pending fixed expenses with name, remaining amount, due date (if available), and payment status. Users can access payment actions directly.

**FR-05.4 — Expense Summary**
- Include both `variable_expense` and `fixed_payment` (grouping fixed payments using `fixed_occurrences.category_id`).
- Display a simple category breakdown with totals and percentages using largest-remainder rounding so percentages sum to `100%`.
- Display `"No expenses yet"` when total expenses are zero.
- *(Interactive chart drill-down is deferred beyond MVP.)*

**FR-05.5 — Income Summary** — Display total earned income and a breakdown by income source. Opening Balance and Carried Balance must be distinguishable from earned income.

**FR-05.6 — Navigation** — Transaction history (`All`, `Income`, `Expenses` filters); Fixed Expenses; income and expense entry forms; Historical Cycles accessed from Dashboard.

### FR-06 — Safe to Spend

**FR-06.1 — Calculation**

```
SafeToSpend = WalletBalance - PendingObligations
```

Pending Obligations is the sum of unpaid amounts from fixed expenses whose status is Pending.

**FR-06.2 — Behavior**
- Safe to Spend is informational.
- It must never prevent a transaction.
- Users can spend more than the calculated amount.
- Negative values are allowed and must be clearly displayed.

**FR-06.3 — Daily Spending Indicator**

```text
DailyAverage = SafeToSpend / RemainingDays
```

- The value is informational, not a restriction.
- It updates when transactions or obligations change.
- `RemainingDays`: number of calendar days remaining in the current cycle, including today (via injected `Clock`).
- Round `DailyAverage` to the nearest piastre using standard Dart rounding (`.round()`), including negative values.
- Display negative `SafeToSpend` and `DailyAverage` clearly; never replace negative values with zero.
- During a no-active-cycle gap, do not calculate active-cycle `DailyAverage`.
- *(Optional minimum daily spending preference and a dedicated Settings screen are deferred beyond MVP.)*

## 6. Business Rules

| ID | Rule |
| --- | --- |
| BR-01 | Currency is EGP only. |
| BR-02 | Only one active cycle exists at a time. |
| BR-03 | Every financial transaction belongs to a cycle. |
| BR-04 | Opening Balance is not earned income. |
| BR-05 | Carried Balance is separate from earned income. |
| BR-06 | Pending expenses do not reduce Wallet Balance. |
| BR-07 | Only actual payments reduce Wallet Balance. |
| BR-08 | Skip removes an unpaid obligation from Safe to Spend. |
| BR-09 | Partial payments are supported. |
| BR-10 | Closed cycles are read-only. |
| BR-11 | No debt tracking or external financing. |
| BR-12 | Safe to Spend never blocks spending. |
| BR-13 | Financial calculations must be consistent after edits and deletions. |
| BR-14 | Fixed templates generate new obligations in new cycles only when active. |
| BR-15 | Template edits must not silently modify existing cycle obligations. |
| BR-16 | Cycle closing must execute exactly once. |
| BR-17 | Skipped cycles generate no cycle, transaction, or fixed-expense occurrence records, and accumulate no obligations. |
| BR-18 | Previous cycle balances are never automatically carried forward; Carried Balance is added manually by the user. |

## 7. Main User Scenarios

**Scenario A — First-Time Setup:** open app → create first cycle → select start/end dates → enter Opening Balance → add income sources → configure recurring fixed expenses → dashboard opens. *Result: the user sees their initial financial situation.*

**Scenario B — Add Income:** Add Income → select or create source → enter amount and date → confirm → Wallet Balance and dashboard update.

**Scenario C — Add Variable Expense:** Add Expense → enter amount → select category → optional description → confirm → amount deducted from Wallet Balance.

**Scenario D — Pay Fixed Expense:** Fixed Expenses → select Pending obligation → Mark as Paid → enter actual amount → payment recorded → remaining amount and balances update.

**Scenario E — Partial Payment:** expected 1,000; user pays 700; wallet decreases by 700; remaining 300 stays Pending; Safe to Spend accounts for the 300.

**Scenario F — Skip Fixed Expense:** open Pending obligation → Skip → status changes → remaining amount leaves Pending Obligations → Wallet Balance unchanged.

**Scenario G — Automatic Cycle Transition:** cycle expires at 00:00 on the day after its end date → no manual confirmation required → expired cycle closes automatically (read-only) → next cycle becomes active aligned to the next calendar month (starting on the 1st and ending on the last day of that month, without carrying forward custom dates or using a fixed 30-day duration) → active templates generate new obligations → no balance is carried forward automatically.

**Scenario H — Returning After an Absence:** January is the last active cycle → user does not open the app during February and March → user opens the app in April → January is closed as read-only → February and March are treated as Skipped (no cycle records, transactions, or obligations created or accumulated) → April 1–April 30 becomes the current active cycle → only April's fixed-expense occurrences are generated.

**Scenario I — Manual Carried Balance:** in the active cycle, user manually adds an incoming transaction and classifies it as Carried Balance → Wallet Balance increases → Carried Balance is displayed separately from earned income.

## 8. Data & Database Requirements
The MVP uses a local SQLite database managed by Drift (`PRAGMA foreign_keys = ON`, integer piastres, `'YYYY-MM-DD'` calendar dates, UTC epoch ms audit timestamps). See [DATABASE_DESIGN.md](DATABASE_DESIGN.md) for the full normalized schema.

### 8.1 Normalized Tables

| Table | Purpose |
| --- | --- |
| `cycles` | Active and closed budget cycle records (`dates_locked` monotonic guard) |
| `categories` | Income sources and expense categories |
| `fixed_templates` | Recurring fixed expense definitions |
| `fixed_occurrences` | Per-cycle fixed expense obligation snapshots (`pending` / `paid` / `skipped`) |
| `transactions` | Cash-affecting financial records (`opening_balance`, `income`, `carried_balance`, `variable_expense`, `fixed_payment`) |
