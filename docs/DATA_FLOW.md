# Masroofy — Data Flow

> **Status: FINALIZED — aligned with approved `PRD.md`, `BUSINESS_RULES.md`, `DATABASE_DESIGN.md`, `TECHNICAL_ARCHITECTURE.md`, `FINANCIAL_LOGIC.md`, and `OPEN_DECISIONS.md`.**

## 1. Purpose & Responsibility
This document describes how data flows across Masroofy's three architectural layers—**Features** (UI + Cubits), **Domain** (Pure Dart Models & Calculators), and **Data** (Drift Repositories + SQLite)—ensuring:
- Local-first operation with no cloud sync, authentication, or background jobs (`MVP_SCOPE.md`, `TECHNICAL_ARCHITECTURE.md`).
- Strict separation of UI from business logic and validation (`PRD.md` FR-04.3, `TECHNICAL_ARCHITECTURE.md`).
- Zero duplicated mutable financial state (`DATABASE_DESIGN.md`).
- Reactive recalculation on every mutation via Drift `watch()` streams (`BR-13`).

---

## 2. Architectural Layers & Dependency Flow

```text
[ Features: Flutter Widgets (Material 3) + go_router (StatefulShellRoute.indexedStack) ]
          │  User intents / form syntax validation
          │  BlocProvider resolves Repos from GetIt → injects into Cubit constructors
          ▼
[ Features: Cubits (flutter_bloc) ]
          │  Subscribes to Drift watch() streams; calls Repository mutations
          ├──────────────────────────────────┐
          ▼                                  ▼
[ Domain: Pure Dart ]              [ Data: Concrete Drift Repositories ]
  - Immutable Domain Models          - CycleRepository (centralizes reconciliation)
  - FinancialCalculator              - TransactionRepository
  - CycleScheduleCalculator          - FixedExpenseRepository
  - Clock abstraction                - CategoryRepository
  - Typed Domain Exceptions                  │
          ▲                                  ▼
          └────────────── maps rows ──[ Local SQLite via Drift (PRAGMA foreign_keys = ON) ]
```

### Layer Rules
1. **Features (`Widgets` + `Cubits`):**
   - Widgets render immutable state and perform only surface form syntax checks (e.g., required text, numeric format). All business invariants live outside Widgets.
   - `BlocProvider` obtains concrete repositories from `GetIt` and injects them into Cubits via constructors. **Widgets and Cubits never access `GetIt` directly.**
   - Cubits subscribe to repository Drift `watch()` streams, invoke pure `FinancialCalculator` functions to build UI state, and catch typed domain/repository exceptions to emit error states.
2. **Domain (Pure Dart):**
   - Contains immutable models independent of Drift-generated classes, `Clock`, `FinancialCalculator`, `CycleScheduleCalculator`, and typed exceptions (`ClosedCycleException`, `NoActiveCycleException`, `DuplicateCategoryException`, `InvalidTransactionException`).
3. **Data (Repositories + Drift/SQLite):**
   - Concrete repositories only (no unnecessary `UseCase` classes or redundant repository interfaces).
   - Expose reactive Drift `watch()` streams and execute all multi-step writes inside atomic `db.transaction(...)` blocks.
   - `CycleRepository` centralizes cycle reconciliation (`reconcileIfNeeded`) using the injected `Clock`.

---

## 3. Core End-to-End Data Flows

### 3.1 Cycle Reconciliation Flow (`CycleRepository.reconcileIfNeeded`)
Covers `PRD.md` FR-01.3–FR-01.5, `BUSINESS_RULES.md`, and `DATABASE_DESIGN.md` §7.

- **Triggers:** Called on **app startup**, on **app resume (`AppLifecycleListener`)**, and **as a pre-write guard before any financial mutation** (handles midnight `00:00` rollover while the app is open). **Never** called inside `go_router` `redirect`.
- **Execution (Single Atomic Drift Transaction):**
  1. Read `local_today` (`'YYYY-MM-DD'`) from injected `Clock`.
  2. Query `cycles` for `status = 'active'` (and check whether any `closed` cycles exist).
  3. **Case A — No cycles exist at all:** First launch; no DB write. Startup state routes user to `/onboarding`.
  4. **Case B — Active cycle exists and `local_today <= active_cycle.end_date`:** Cycle is valid; no transition needed.
  5. **Case C — Active cycle exists and `local_today > active_cycle.end_date` (Expired at `00:00`):**
     - Re-read active cycle (`status = 'active' AND closed_at IS NULL`) to guarantee single closing (`BR-16`).
     - Update expired cycle: `status = 'closed'`, `closed_at = clock.nowUtcMs()`, `updated_at = clock.nowUtcMs()`.
     - **Do not** create any `carried_balance` transaction (`BR-18`).
     - **Do not** create `cycles`, `fixed_occurrences`, or `transactions` rows for any skipped intermediate calendar months (`BR-17`).
     - Check whether `local_today` is still within the same calendar month as an early-ending first cycle (e.g., `Dec 15–Dec 20` expired, `local_today` is `Dec 21–Dec 31`):
       - **If yes:** Leave `0` active cycles in `cycles` (no-active-cycle gap until `Jan 1`). Dashboard shows the next cycle start date, disables financial transaction creation, and omits active-cycle `DailyAverage`.
       - **If no:** Insert a new active cycle for `local_today`'s calendar month (`YYYY-MM-01` to month-end, Feb `28`/`29`) and generate `fixed_occurrences` (`status = 'pending'`) for all `fixed_templates` where `is_active = 1`.
  6. **Case D — `0` active cycles exist (post-first-cycle gap) and `local_today` is in a subsequent calendar month:**
     - Insert active cycle for `local_today`'s calendar month (`YYYY-MM-01` to month-end) and generate `fixed_occurrences` for active templates (skipping any missed months).

### 3.2 First-Time Onboarding & First Cycle Creation
Covers `USER_FLOWS.md` #1, #2 and `PRD.md` FR-01.1, FR-02.4.

1. User chooses first cycle `start_date` (`<= local_today` via injected `Clock`) and `end_date` (prefilled with last day of `start_date`'s calendar month, editable; validated `start_date <= end_date`), enters Opening Balance (`>= 0`, up to 2 decimal places), and optionally adds income sources and fixed expense templates.
2. `CycleRepository` executes an atomic Drift transaction:
   - Inserts first `cycles` row (`status = 'active'`, `dates_locked = false`).
   - If Opening Balance `> 0 EGP`, inserts `opening_balance` in `transactions` and sets `cycles.dates_locked = true` (permanently locking first-cycle date editing per `FR-01.2`). If `0 EGP`, no `opening_balance` row is created (`dates_locked` remains `false` until the first transaction is recorded).
   - Inserts any custom `categories` / `fixed_templates` alongside pre-seeded defaults.
   - Generates `fixed_occurrences` (`status = 'pending'`) for all active `fixed_templates`, resolving each `due_date` independently from `fixed_templates.due_day` (clamped to month length, or set to `end_date` if outside the custom first cycle's date range, without modifying `fixed_templates.due_day`).
3. `go_router` navigates to the `StatefulShellRoute.indexedStack` Dashboard; Drift `watch()` streams emit the initial read-model.

### 3.3 Adding Income, Variable Expense, or Manual Carried Balance
Covers `USER_FLOWS.md` #3, #4, #11 and `PRD.md` FR-02, FR-03.1.

1. User submits form via feature Cubit (`amount > 0`, up to 2 decimal places; category/source for `income`/`variable_expense` or none for `carried_balance`; `date`; optional `note`).
2. `TransactionRepository`:
   - Calls `CycleRepository.reconcileIfNeeded` first.
   - Verifies an active cycle exists; if in a post-first-cycle no-active-cycle gap, throws `NoActiveCycleException`.
   - Validates `active_cycle.start_date <= date <= MIN(active_cycle.end_date, clock.localToday())` using the injected `Clock`. Note: `SafeToSpend` and negative `WalletBalance` are **never** checked as blocking conditions (`BR-12`).
   - Inserts inline new `categories` row (if created), inserts the `transactions` row (`income`, `variable_expense`, or `carried_balance`), and sets `cycles.dates_locked = true` if not already locked (permanent lock). Multiple `carried_balance` rows are permitted per active cycle.
3. Drift `watch()` streams notify Dashboard and Transactions Cubits → `FinancialCalculator` recomputes `WalletBalance`, `SafeToSpend`, `DailyAverage`, and summaries (`BR-13`).

### 3.4 Fixed Expense Templates, Occurrences, Payments & Skip
Covers `PRD.md` FR-03.3–FR-03.8 and `USER_FLOWS.md` #5, #6, #7.

1. **Template Create / Edit / Disable / Delete (`FixedExpenseRepository`):**
   - Validates `default_amount > 0` (zero-value templates are invalid) and writes to `fixed_templates` (preserving `due_day` `1–31` as stored). Users disable a template (`is_active = false`) to stop generating future occurrences, preserving all historical occurrences and related `fixed_payment` transactions. Existing `fixed_occurrences` rows are **never** altered (`BR-15`).
   - Creating a new template or re-enabling a disabled template during an active cycle must **not** generate an occurrence in the current cycle (no retroactive generation); both take effect starting from the next active cycle.
   - Permanent deletion is allowed **only** if the template has never generated any `fixed_occurrences` (`ON DELETE RESTRICT` enforces referential integrity); otherwise deletion is rejected and only disabling is permitted.
2. **Pay / Partial Pay / Overpay (`FixedExpenseRepository`):**
   - Runs `CycleRepository.reconcileIfNeeded` and verifies active cycle (`NoActiveCycleException` / `ClosedCycleException` otherwise).
   - Validates payment `date` (`active_cycle.start_date <= date <= MIN(active_cycle.end_date, clock.localToday())`) and `amount > 0` (overpayment above `remaining` is allowed).
   - Inside a single Drift transaction:
     - Inserts `fixed_payment` row into `transactions` with `occurrence_id = occurrence.id` and `cycle_id = occurrence.cycle_id`.
     - Recomputes `paid = SUM(fixed_payment.amount)` for that `occurrence_id` and floors `remaining = MAX(expected_amount - paid, 0)`.
     - Updates `fixed_occurrences.status`: `'pending'` if `paid < expected_amount`, `'paid'` if `paid >= expected_amount` (when not `'skipped'`).
3. **Skip & Un-Skip (`FixedExpenseRepository`):**
   - Runs pre-write reconciliation and verifies active cycle.
   - **Skip:** Updates `fixed_occurrences.status = 'skipped'`. Any prior partial payments remain in `transactions` and keep their Wallet Balance impact; only the unpaid remainder leaves `PendingObligations` (`BR-08`).
   - **Un-skip:** Updates `fixed_occurrences.status` back to `'pending'` (`paid < expected_amount`) or `'paid'` (`paid >= expected_amount`) inside an atomic transaction.
4. Drift `watch()` streams emit updated `fixed_occurrences` and `transactions` → Cubits recompute `PendingObligations`, `WalletBalance`, `SafeToSpend`, and `DailyAverage`.

### 3.5 Editing or Deleting Transactions
Covers `USER_FLOWS.md` #8 and `PRD.md` FR-02.6, FR-03.1.

1. `TransactionRepository` calls `CycleRepository.reconcileIfNeeded` and verifies the target transaction's cycle has `status = 'active'` (throws `ClosedCycleException` if `'closed'`, `BR-10`).
2. Updates or deletes the row (`income`, `variable_expense`, `carried_balance`, `opening_balance`, or `fixed_payment`). Deleting a transaction never resets `cycles.dates_locked`. When a `fixed_payment` is edited or deleted, `FixedExpenseRepository` / `TransactionRepository` atomically recomputes occurrence `paid` and synchronizes `fixed_occurrences.status` (`'pending'` ↔ `'paid'`).
3. Drift `watch()` streams trigger reactive recalculation across all active Cubits (`BR-13`).

### 3.6 Historical Cycles, Transactions Filters, First-Cycle Date Edit & Category Management
Covers `PRD.md` FR-01.2, FR-01.6, FR-02.1, FR-03.2, FR-05.4.

1. **Historical Cycles:** Accessed from Dashboard; `CycleRepository` loads `closed` cycles and their `transactions` / `fixed_occurrences`; `FinancialCalculator` computes read-only summaries; UI hides/disables all mutation controls (`BR-10`).
2. **Dashboard Expense Summary:** Aggregates `variable_expense` and `fixed_payment` (via `fixed_occurrences.category_id`) into a simple category breakdown with largest-remainder percentages (`"No expenses yet"` when `0`); interactive chart drill-down is deferred beyond MVP.
3. **Transactions List & Filters:** Displays all 5 transaction types with `All`, `Income` (earned `income` only; `opening_balance` and `carried_balance` appear in `All` only), and `Expenses` (`variable_expense` + `fixed_payment`) filters; `fixed_payment` resolves display name and category from its linked `fixed_occurrence`.
4. **First-Cycle Date Edit:** Accessed from Dashboard cycle date area while `cycles.dates_locked == false`.
5. **Category / Income Source Management (`CategoryRepository`):** Supports create, rename, archive (`is_archived` hides from new pickers while keeping active templates generating occurrences and historical records readable), and unused-only permanent delete (`ON DELETE RESTRICT`). Default seeded items follow the same rules.

---

## 4. Routing & Navigation Flow (`go_router`)
- `StatefulShellRoute.indexedStack` hosts the 3 persistent bottom-navigation tabs:
  - `/home` (`dashboard`)
  - `/transactions` (`transactions`)
  - `/fixed-expenses` (`fixed_expenses`)
- Supporting routes sit outside/above the shell: `/onboarding`, `/transactions/add`, `/transactions/:id`, `/fixed-expenses/templates/form`, `/cycles/history` (accessed from Dashboard). `Settings` is deferred beyond MVP.
- Startup bootstrap Cubit runs `CycleRepository.reconcileIfNeeded()` and checks if any cycles exist before presenting the initial route—avoiding DB mutations inside `go_router` `redirect`.

---

## 5. Open Questions / TBD Checklist
All technical architecture and product data-flow decisions are finalized (`OPEN_DECISIONS.md`). Zero unresolved items remain.
