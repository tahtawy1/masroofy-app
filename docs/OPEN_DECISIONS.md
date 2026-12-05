# Masroofy — Open Product & Business Decisions

**Sources Reviewed:**
`PRD.md`, `BUSINESS_RULES.md`, `MVP_SCOPE.md`, `USER_FLOWS.md`, `DATABASE_DESIGN.md`, `FINANCIAL_LOGIC.md`, `DATA_FLOW.md`, `TECHNICAL_ARCHITECTURE.md`, `PRD_REVIEW.md`, `DATABASE_REVIEW.md`, `ARCHITECTURE_REVIEW.md`.

> **Status: ALL DECISIONS RESOLVED (2026-12-05).**
> Zero unresolved product or business decisions remain for the Masroofy MVP.

---

## 1. Implementation-Blocking Decisions
*None. All implementation-blocking decisions (`OD-01`–`OD-13`) have been resolved.*

---

## 2. Deferrable Decisions
*None. All deferrable decisions (`OD-14`–`OD-16`) have been resolved.*

---

## 3. Prioritized Decision List
*All decisions have been resolved and moved to the Resolved Decisions Log below.*

---

## 4. Resolved Decisions Log

- **`OD-01` (Fixed expense overpayment) — Resolved (2026-12-05):**
  - Overpayment (`paid > expected_amount`) is allowed. Record the full `fixed_payment`, floor `remaining` at `0` (`MAX(expected_amount - paid, 0)`), and mark the occurrence `'paid'` when `total_paid >= expected_amount`.
- **`OD-02` (Independent `fixed_payment` edit/delete) — Resolved (2026-12-05):**
  - Individual `fixed_payment` transactions can be edited or deleted while their cycle is active. Recompute occurrence totals and synchronize `fixed_occurrences.status` (`'pending'` ↔ `'paid'`) atomically in the same DB transaction.
- **`OD-03` (Skip after partial payment & un-skipping) — Resolved (2026-12-05):**
  - Skipping after partial payment preserves previous `fixed_payment` rows and their `WalletBalance` impact, removing only the unpaid remainder from `PendingObligations`.
  - Un-skipping is allowed during an active cycle, restoring status (`'pending'` or `'paid'`) based on `total_paid` vs. `expected_amount`.
- **`OD-04` (Fixed template `due_day`, `default_amount`, mid-cycle activation, & unused deletion) — Resolved (2026-12-05):**
  1. Preserve `fixed_templates.due_day` (`1–31`) unmodified; calculate each occurrence's `due_date` independently per cycle with month-end clamping (`31` → Feb `28`/`29`), and fall back to `cycles.end_date` for the custom first cycle if outside `[start_date, end_date]`.
  2. `fixed_templates.default_amount` must be strictly `> 0` (`CHECK(default_amount > 0)`); zero-value templates are invalid.
  3. Creating or re-enabling a template mid-cycle does **not** generate an occurrence in the current cycle (no retroactive generation); both start from the next active cycle.
  4. A template can be permanently deleted only if it has never generated any `fixed_occurrences`; otherwise deletion is disallowed and only disabling (`is_active = false`) is permitted.
- **`OD-05` (`Opening Balance` `0 EGP`, mutability, & permanent first-cycle date locking) — Resolved (2026-12-05):**
  1. `Opening Balance = 0 EGP` creates no `opening_balance` row (`transactions.amount` requires `> 0`).
  2. `opening_balance` can be edited or deleted while its first cycle is active; closed cycles remain read-only.
  3. Creating the first financial transaction permanently locks first-cycle `start_date` and `end_date` (`cycles.dates_locked = 1`); deleting that transaction later does **not** unlock the dates.
- **`OD-06` (Transaction `date` bounds & first-cycle `start_date`) — Resolved (2026-12-05):**
  - First-cycle `start_date` cannot be in the future (`start_date <= local_today`).
  - Transaction `date` must satisfy `active_cycle.start_date <= transaction.date <= MIN(active_cycle.end_date, local_today)` using the injected `Clock`.
- **`OD-07` (Negative `WalletBalance` allowance) — Resolved (2026-12-05):**
  - `WalletBalance` is allowed to become negative. Never block real financial transactions due to insufficient balance.
- **`OD-08` (`DailyAverage` rounding, negative display, & no-active-cycle gap) — Resolved (2026-12-05):**
  - `RemainingDays` includes today; `DailyAverage = SafeToSpend / RemainingDays`, rounded to the nearest piastre using standard Dart rounding (`.round()`), including negative values.
  - Display negative `SafeToSpend` and `DailyAverage` clearly; never replace negative values with zero.
  - During a no-active-cycle gap, display the next cycle start date, disable financial transaction creation, and do not calculate active-cycle `DailyAverage`.
- **`OD-09` (Monetary input precision & display formatting) — Resolved (2026-12-05):**
  - Accept up to two decimal places on input, store as integer piastres, and hide trailing `.00` in display formatting.
- **`OD-10` (Dashboard Expense Summary scope, rounding, & empty state) — Resolved (2026-12-05):**
  - Include both `variable_expense` and `fixed_payment` (grouped via `fixed_occurrences.category_id`).
  - Use largest-remainder percentage rounding so displayed percentages sum to `100%`.
  - Show `"No expenses yet"` when total expenses equal `0`.
- **`OD-11` (Seeded categories/sources & rename / archive / delete rules) — Resolved (2026-12-05):**
  - Seed income sources: `Salary`, `Freelance`, `Allowance`, `Gift`, `Other`.
  - Seed expense categories: `Food`, `Transportation`, `Shopping`, `Entertainment`, `Education`, `Health`, `Bills`, `Other`.
  - Allow create, rename, and archive (`is_archived`, hiding from new transaction/template pickers while keeping existing active templates generating occurrences and historical records readable), and permanent deletion only when never referenced (`ON DELETE RESTRICT`). Default seeded items follow the same rules.
- **`OD-12` (First-cycle date edit UI, Historical Cycles, & `Transactions` scope) — Resolved (2026-12-05):**
  - First-cycle date editing is accessed from the Dashboard cycle date area while `dates_locked = false`.
  - Historical Cycles are accessed from the Dashboard, are read-only, and show cycle summary and transactions.
  - `Transactions` screen includes all 5 transaction types (`opening_balance`, `income`, `carried_balance`, `variable_expense`, `fixed_payment`) with filters `All`, `Income` (earned income only; `opening_balance` and `carried_balance` appear in `All` only), and `Expenses`. `fixed_payment` display name and category come from its linked `fixed_occurrence`.
- **`OD-13` (Truncated `PRD.md` §8.1) — Resolved (2026-12-05):**
  - Original text is unrecoverable; all explicit database requirements are documented in `DATABASE_DESIGN.md` and `PRD.md` §8.1.
- **`OD-14` (Minimum daily spending preference & `Settings` screen) — Resolved (2026-12-05):**
  - Deferred beyond MVP.
- **`OD-15` (Interactive chart drill-down) — Resolved (2026-12-05):**
  - Deferred beyond MVP; MVP uses a simple category breakdown with totals and percentages.
- **`OD-16` (First-cycle default end date prefill) — Resolved (2026-12-05):**
  - Prefill first-cycle `end_date` with the last day of `start_date`'s calendar month, keeping it editable.
