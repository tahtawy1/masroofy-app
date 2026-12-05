# Masroofy — Financial Logic

> **Status: FINALIZED — aligned with approved `PRD.md`, `BUSINESS_RULES.md`, `DATABASE_DESIGN.md`, `TECHNICAL_ARCHITECTURE.md`, and `OPEN_DECISIONS.md`.**

## 1. Purpose & Responsibility
This document defines all financial formulas, monetary units, record classifications, calculation invariants, and edge cases for the Masroofy MVP.

- Financial calculations live in pure Dart domain calculators (`FinancialCalculator`, `CycleScheduleCalculator`) with **zero** Flutter or Drift dependencies (`PRD.md` FR-04.3, `TECHNICAL_ARCHITECTURE.md`).
- Financial calculations are unit-tested independently using immutable domain models and an injected `Clock`.
- No duplicated mutable balance values are stored; all balances and indicators are derived from cycle records (`PRD.md` FR-04.3, `DATABASE_DESIGN.md`).

---

## 2. Currency & Monetary Representation
- **Currency:** EGP only (`BR-01`, `BUSINESS_RULES.md`).
- **Internal Unit:** Integer **piastres**, where `1 EGP = 100 piastres` (`DATABASE_DESIGN.md`, `TECHNICAL_ARCHITECTURE.md`).
- **Input / Display Formatting:**
  - User-entered Income, Variable Expense, Fixed Payment, and Fixed Template `default_amount` values must be strictly greater than zero (`> 0`); zero-value fixed expense templates are invalid.
  - An Opening Balance of `0 EGP` creates no `opening_balance` transaction record (`> 0` when stored).
  - Inputs accept up to two decimal places, stored as integer piastres; display formatting hides trailing `.00` (e.g., `25 EGP`, `25.50 EGP`).

---

## 3. Cycle-Scoped Financial Classifications
Every financial transaction in `transactions` belongs to exactly one budget cycle (`BR-03`), and calculations for a cycle consider only records belonging to that `cycle_id`. Non-monetary obligations live in `fixed_occurrences`.

| Record / Concept | Table | Classification | Effect on Wallet Balance | Included in Earned Income? | Effect on Safe to Spend |
| --- | --- | --- | --- | --- | --- |
| Opening Balance (`opening_balance`) | `transactions` | Initial money (`> 0` only; `0 EGP` omitted; editable/deletable in active first cycle) | Increases (`+`) | No (`BR-04`) | Increases via Wallet Balance |
| Earned Income (`income`) | `transactions` | Earned income | Increases (`+`) | Yes | Increases via Wallet Balance |
| Carried Balance (`carried_balance`) | `transactions` | Manual carry-forward | Increases (`+`) | No (`BR-05`, `BR-18`) | Increases via Wallet Balance |
| Variable Expense (`variable_expense`) | `transactions` | Paid expense | Decreases (`-`) | N/A | Decreases via Wallet Balance |
| Fixed Expense Payment (`fixed_payment`) | `transactions` | Paid expense | Decreases (`-`) | N/A | Decreases via Wallet Balance & reduces Pending Obligations |
| Pending Fixed Occurrence (`status = 'pending'`) | `fixed_occurrences` | Unpaid / partial obligation | None (`BR-06`) | N/A | Decreases (`-`) via Pending Obligations (`remaining`) |
| Paid Fixed Occurrence (`status = 'paid'`) | `fixed_occurrences` | Fully paid obligation | None (payments already deducted) | N/A | None (`remaining == 0`) |
| Skipped Fixed Occurrence (`status = 'skipped'`) | `fixed_occurrences` | Skipped obligation | None (prior partial payments stay deducted in `transactions`) | N/A | Excluded from Pending Obligations (`BR-08`) |

---

## 4. Core Formulas

### 4.1 Wallet Balance
Represents the actual money currently available to the user in the cycle (`PRD.md` FR-04.1, `BUSINESS_RULES.md`):

```text
WalletBalance = OpeningBalance + EarnedIncome + CarriedBalance - PaidExpenses
```

Where, for a given `cycle_id` (all values in integer piastres):
- `OpeningBalance` = `SUM(transactions.amount WHERE type = 'opening_balance')` (`0` if none)
- `EarnedIncome` = `SUM(transactions.amount WHERE type = 'income')` (`0` if none)
- `CarriedBalance` = `SUM(transactions.amount WHERE type = 'carried_balance')` (`0` if none)
- `PaidExpenses` = `SUM(transactions.amount WHERE type IN ('variable_expense', 'fixed_payment'))` (`0` if none)

**Negative Wallet Balance:**
- `WalletBalance` may become negative (`PaidExpenses > OpeningBalance + EarnedIncome + CarriedBalance`); real financial transactions are never blocked due to insufficient balance. Negative `WalletBalance` values must be displayed clearly.

### 4.2 Fixed Expense Occurrence Math & Statuses
Each active fixed expense template generates one `fixed_occurrences` row per active cycle (`BR-14`), snapshotting `expected_amount`, `name_snapshot`, `category_id`, and `due_date` so later template edits never alter existing cycles (`BR-15`).

- **Occurrence `due_date` Calculation:** When a template specifies `due_day` (`1–31`), the stored template `due_day` is preserved unmodified, and each occurrence's `due_date` is calculated independently for its cycle. If `due_day` exceeds the number of days in the target month, `due_date` is clamped to that month's last day (e.g., `due_day = 31` in February becomes Feb `28` or `29`). For the custom first cycle only, if the calculated `due_date` falls outside `[start_date, end_date]`, the occurrence uses the cycle's `end_date`.

For a given `fixed_occurrences` row:

```text
PaidAmount = COALESCE(SUM(fixed_payment.amount WHERE occurrence_id = occurrence.id), 0)
RemainingAmount = MAX(ExpectedAmount - PaidAmount, 0)
```

- **Status Rules (`DATABASE_DESIGN.md` §4, `PRD.md` FR-03.5–FR-03.7):**
  - **Skipped (`'skipped'`):** User explicitly skips the obligation for the current cycle. Excluded from `PendingObligations` (`BR-08`).
  - **Pending (`'pending'`):** `status != 'skipped'` and `PaidAmount < ExpectedAmount` (includes both unpaid `PaidAmount == 0` and partial payments `0 < PaidAmount < ExpectedAmount`). Only `PaidAmount` reduces `WalletBalance` (`BR-07`), while `RemainingAmount` stays in `PendingObligations` (`BR-09`).
  - **Paid (`'paid'`):** `status != 'skipped'` and `PaidAmount >= ExpectedAmount` (`RemainingAmount == 0`).

- **Overpayment, Payment Editing, & Skip / Un-Skip Rules (`DATABASE_DESIGN.md` §4):**
  - **Overpayment:** Allowed. The full `fixed_payment` is recorded, `RemainingAmount` floors at `0` (`MAX(ExpectedAmount - PaidAmount, 0)`), and status becomes `'paid'` when `PaidAmount >= ExpectedAmount`.
  - **Individual `fixed_payment` Edit/Delete:** Allowed while the cycle is active; atomically recomputes `PaidAmount`, `RemainingAmount`, and synchronizes `status` (`'pending'` ↔ `'paid'`) inside the same DB transaction.
  - **Skip After Partial Payment & Un-Skip:** Skipping preserves any prior `fixed_payment` rows and their `WalletBalance` impact, removing only the unpaid remainder from `PendingObligations`. Un-skipping is allowed during an active cycle, restoring `status` to `'pending'` (`PaidAmount < ExpectedAmount`) or `'paid'` (`PaidAmount >= ExpectedAmount`).
- **Template `default_amount` Validation, Mid-Cycle Activation, & Deletion:** `fixed_templates.default_amount` must be strictly `> 0` (zero-value templates are invalid; disable a template to stop future occurrences). Creating a new template or re-enabling a disabled template during an active cycle does **not** generate an occurrence in the current cycle (no retroactive generation); both start generating occurrences from the next active cycle. A template can be permanently deleted only if it has never generated any `fixed_occurrences`; otherwise deletion is disallowed and it can only be disabled, preserving all historical occurrences and payment transactions.

### 4.3 Pending Obligations
Represents the total unpaid fixed expense commitments remaining in the active cycle (`PRD.md` FR-06.1, `DATABASE_DESIGN.md` §4):

```text
PendingObligations = SUM(MAX(ExpectedAmount - PaidAmount, 0))
```
evaluated **per occurrence** first, across all `fixed_occurrences` in the cycle where `status = 'pending'`. (Never compute a global `SUM(ExpectedAmount) - SUM(PaidAmount)` across multiple occurrences.)

### 4.4 Safe to Spend
Represents available spending capacity after accounting for pending fixed obligations (`PRD.md` FR-06.1, FR-06.2, `BUSINESS_RULES.md`):

```text
SafeToSpend = WalletBalance - PendingObligations
```

Rules:
- `SafeToSpend` is strictly informational (`PRD.md` FR-06.2).
- `SafeToSpend` must **never** block a transaction (`BR-12`).
- Negative values (`SafeToSpend < 0`) are permitted and must be displayed clearly (`PRD.md` FR-06.2, `BUSINESS_RULES.md`).

### 4.5 Daily Spending Indicator (`DailyAverage`)
Provides an approximate daily spending amount for the remainder of the active cycle (`PRD.md` FR-06.3):

```text
DailyAverage = SafeToSpend / RemainingDays
```

Where:
- `RemainingDays` = number of local calendar days remaining in the current cycle, **including today** (`end_date - local_today + 1`, using the injected `Clock`). On `end_date` itself (since `end_date` is inclusive), `RemainingDays = 1`.
- Informational only; must not create intrusive warnings (`PRD.md` FR-06.3).

- **Rounding & Display Rules (`PRD.md` FR-06.3):**
  - **Rounding:** Round `DailyAverage` to the nearest piastre using standard Dart rounding (`.round()`, half away from zero), including negative values.
  - **Negative Display:** Display negative `SafeToSpend` and `DailyAverage` clearly; never replace negative values with zero.
  - **No-Active-Cycle Gap:** During a post-first-cycle gap (`0` active cycles), do not calculate active-cycle `DailyAverage`; Dashboard displays the next cycle start date and disables financial transaction creation.
  - **Deferred:** Optional minimum daily spending preference and a dedicated Settings screen are deferred beyond MVP.

---

## 5. Dashboard Summaries

### 5.1 Income Summary (`PRD.md` FR-05.5)
- **Total Earned Income** = `SUM(transactions.amount WHERE type = 'income')` for the cycle.
- **Breakdown by Income Source** = `SUM(transactions.amount WHERE type = 'income')` grouped by `category_id` (`categories` where `kind = 'income_source'`).
- `OpeningBalance` and `CarriedBalance` must **not** be included in Total Earned Income (`BR-04`, `BR-05`) and must be displayed separately.

### 5.2 Expense Summary (`PRD.md` FR-05.4)
- **Scope:** Includes both `variable_expense` and `fixed_payment` (grouping `fixed_payment` rows using `fixed_occurrences.category_id`).
- **Percentages & Rounding:** Uses largest-remainder percentage rounding so displayed category percentages sum to `100%`.
- **Empty State:** Displays `"No expenses yet"` when total expenses equal `0`.
- *(Simple category breakdown with totals and percentages in MVP; interactive chart drill-down is deferred beyond MVP.)*

---

## 6. Budget Cycle Progression, Skipped Months & Carried Balance

### 6.1 Cycle Schedule & Automatic Transition (`PRD.md` FR-01.1–FR-01.4, `BUSINESS_RULES.md`)
- **First Cycle:** User chooses both `start_date` (`<= local_today`) and `end_date` (`start_date <= end_date`; end date prefilled with last day of `start_date`'s calendar month, editable; first cycle may end before month-end).
- **Expiration:** Every cycle's `end_date` is inclusive; the cycle expires automatically at **`00:00` local time** on the day immediately following `end_date` (`local_today > end_date`).
- **Automatic Transition:** Cycles progress according to scheduled dates without manual closing confirmation (`BR-16`: closing executes once). Expired cycles become `closed` (read-only).
- **Subsequent Cycles:** All subsequent cycles strictly align with full calendar months (`YYYY-MM-01` to the last day of that calendar month; February uses `28` or `29` days; no fixed 30-day duration; no carry-over of custom first-cycle dates).
- **No-Active-Cycle Gap:** After a first cycle ends early in its month (e.g., `Dec 15–Dec 20`) and expires on `Dec 21`, **no active cycle exists** (`0` active cycles) during `Dec 21–Dec 31` until `Jan 1` starts (`Jan 1–Jan 31`). During this gap, Dashboard displays the next cycle start date, disables financial transaction creation (`BR-03`), and does not calculate active-cycle `DailyAverage`.

### 6.2 Skipped Months (`PRD.md` FR-01.5, `BUSINESS_RULES.md`, `BR-17`)
- If the user does not open the app during one or more complete calendar months (e.g., Jan active → Feb & Mar missed → returns in April):
  - Missed months are **Skipped** (`0` `cycles`, `fixed_occurrences`, or `transactions` rows created for skipped months).
  - Fixed-expense obligations for skipped months are ignored and never accumulated.
  - Balances are never automatically carried forward.
  - Active `fixed_templates` generate fresh `fixed_occurrences` only for the newly active current month (`April 1–April 30`).

### 6.3 Manual Carried Balance (`PRD.md` FR-02.5, `BUSINESS_RULES.md`, `BR-18`)
- Previous cycle balances are **never** automatically carried forward.
- In an active cycle, the user may manually add one or more `carried_balance` transactions (`amount > 0`).
- `CarriedBalance` increases `WalletBalance`, is excluded from `EarnedIncome`, and can be edited or deleted while the cycle is active.

---

## 7. Financial Consistency & Immutability Rules
1. **Recalculation on Mutation (`BR-13`):** Adding, editing, or deleting any transaction or updating a fixed occurrence triggers reactive recalculation of `WalletBalance`, `PendingObligations`, `SafeToSpend`, `DailyAverage`, and summaries.
2. **Closed Cycle Immutability (`BR-10`):** Closed cycles and all associated `fixed_occurrences` and `transactions` are strictly read-only.
3. **First-Cycle Date Locking (`FR-01.2`):** First-cycle `start_date` and `end_date` are editable only before any financial transaction has ever been recorded (`cycles.dates_locked = 0`). Recording the first `transactions` row (including `opening_balance > 0`) permanently locks first-cycle dates (`dates_locked = 1`); deleting that transaction later does not unlock them. Subsequent calendar-aligned cycles never allow custom date edits.
4. **No Debt Tracking (`BR-11`):** Unpaid fixed expenses never carry forward as debts.

---

## 8. Open Questions / TBD Checklist
All financial logic decisions are finalized (`OPEN_DECISIONS.md`). Zero unresolved financial logic questions remain.
