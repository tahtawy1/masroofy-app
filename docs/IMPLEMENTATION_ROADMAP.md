# Masroofy — MVP Implementation Roadmap

**Based On Finalized Documentation:**
`PRD.md`, `BUSINESS_RULES.md`, `MVP_SCOPE.md`, `USER_FLOWS.md`, `DATABASE_DESIGN.md`, `FINANCIAL_LOGIC.md`, `DATA_FLOW.md`, `TECHNICAL_ARCHITECTURE.md`, `OPEN_DECISIONS.md`.

**Architecture & Stack:**
Flutter (Material 3) · Dart · SQLite + Drift (`PRAGMA foreign_keys = ON`, `watch()` streams) · `flutter_bloc` (Cubit) · `GetIt` (composition root only) · `go_router` (`StatefulShellRoute.indexedStack`) · Pragmatic 3-layer structure (`Domain` / `Data` / `Features`) · Injected `Clock` · Integer piastres (`1 EGP = 100 piastres`) · `'YYYY-MM-DD'` local calendar dates.

---

## Roadmap Overview

| Epic | Title | Tasks | Primary Layer(s) |
| --- | --- | --- | --- |
| **E1** | Project Setup & Core Foundation | `T1.1`–`T1.3` | `core/` |
| **E2** | Domain Models & Pure Financial / Schedule Calculators | `T2.1`–`T2.3` | `domain/` |
| **E3** | Drift Database Schema, Seeding, DI & Router Shell | `T3.1`–`T3.3` | `core/database/`, `core/di/`, `core/router/` |
| **E4** | Category & Budget Cycle Repositories + Reconciliation | `T4.1`–`T4.3` | `data/`, app lifecycle |
| **E5** | Transaction Repository (Inflows & Variable Expenses) | `T5.1` | `data/` |
| **E6** | Fixed Expenses Repository & Feature UI | `T6.1`–`T6.3` | `data/`, `features/fixed_expenses/` |
| **E7** | Onboarding, Financial Entry Forms & Category Management | `T7.1`–`T7.3` | `features/onboarding/`, `features/transactions/` |
| **E8** | Financial Dashboard (5-Second Rule) | `T8.1`–`T8.2` | `features/dashboard/` |
| **E9** | Transactions Tab & Historical Cycles | `T9.1`–`T9.2` | `features/transactions/`, `features/historical_cycles/` |
| **E10** | End-to-End Integration, Migration Verification & MVP Polish | `T10.1`–`T10.2` | `integration_test/`, `test/` |

**Total Tasks:** `23` tasks across `10` Epics, with `10` Git commit checkpoints.

---

## Epic 1 — Project Setup & Core Foundation

### `T1.1` — Dependencies & Pragmatic 3-Layer Project Skeleton
- **Objective:** Configure `pubspec.yaml` with approved packages and create the `lib/` folder structure.
- **Scope:**
  - Add runtime dependencies: `drift`, `sqlite3_flutter_libs`, `path_provider`, `path`, `flutter_bloc`, `get_it`, `go_router`, `intl`.
  - Add dev dependencies: `drift_dev`, `build_runner`, `bloc_test`.
  - Create folders: `lib/core/{bootstrap,database,di,money,router,theme,time,widgets}`, `lib/domain/{calculators,exceptions,models,time}`, `lib/data/`, `lib/features/{categories,dashboard,fixed_expenses,historical_cycles,onboarding,transactions}`.
- **Dependencies:** None.
- **Acceptance Criteria:**
  - `flutter pub get` and `flutter analyze` succeed cleanly.
  - No unused packages, no `UseCase` folders, and no `wallet` / `safe_to_spend` feature folders exist.
- **Required Tests:** Existing project smoke test passes (`flutter test`).

### `T1.2` — `Clock` Abstraction, Local Calendar Helpers & Typed Domain Exceptions
- **Objective:** Implement deterministic local-calendar time utilities and domain/repository exceptions.
- **Scope:**
  - `Clock` interface (`localToday` returning `'YYYY-MM-DD'` / `LocalDate`, `nowUtcMs`) in `domain/time/` + `SystemClock` implementation in `core/time/`.
  - Pure calendar helpers in `domain/time/`: days-in-month (with leap-year Feb `28`/`29`), month-end calculation, inclusive `RemainingDays` (`end_date - local_today + 1`), `'YYYY-MM-DD'` parsing/formatting/comparison.
  - Typed exceptions in `domain/exceptions/`: `ClosedCycleException`, `NoActiveCycleException`, `LockedCycleDatesException`, `DuplicateCategoryException`, `ReferencedEntityException`, `InvalidTransactionException`.
- **Dependencies:** `T1.1`.
- **Acceptance Criteria:**
  - Zero `DateTime.now()` calls outside `SystemClock`.
  - Leap years (`2024`, `2028`, `2100`) and month boundaries compute accurately.
- **Required Tests:** Pure Dart unit tests for calendar helpers (`RemainingDays`, leap-year Feb, month-end) and exception types.

### `T1.3` — Integer-Piastres Money Parsing & Display Formatting
- **Objective:** Implement money conversion and formatting utilities per `OD-09`.
- **Scope:**
  - Parse user input strings with up to 2 decimal places into integer `int` piastres; reject `> 2` decimal places, invalid characters, or negative inputs where disallowed.
  - Format integer piastres for display: hide trailing `.00` (`2500` → `"25 EGP"`), show 2 decimal digits when fractional piastres are non-zero (`2550` → `"25.50 EGP"`, `2505` → `"25.05 EGP"`), and format negative amounts clearly (`-2550` → `"-25.50 EGP"`).
- **Dependencies:** `T1.1`.
- **Acceptance Criteria:**
  - No `double` arithmetic used for money storage or summation.
  - Parsing and formatting handle `0`, positive, negative, and single/two-decimal values cleanly.
- **Required Tests:** Pure Dart unit tests covering parsing edge cases (`"25"`, `"25.5"`, `"25.50"`, `"25.05"`, `"25.123"` rejected) and display formatting.

> **Git Commit Checkpoint 1:** `chore: setup dependencies, 3-layer skeleton, clock, money utils, and domain exceptions`

---

## Epic 2 — Domain Models & Pure Financial / Schedule Calculators

### `T2.1` — Immutable Domain Models
- **Objective:** Define plain immutable Dart domain models independent of Drift-generated classes.
- **Scope:**
  - Create models: `BudgetCycle`, `Category` (`CategoryKind`), `FixedTemplate`, `FixedOccurrence` (`OccurrenceStatus`: `pending`, `paid`, `skipped`), `MoneyTransaction` (`TransactionType`: `openingBalance`, `income`, `carriedBalance`, `variableExpense`, `fixedPayment`), `CategoryBreakdownItem`, `DashboardSummary`, `HistoricalCycleSummary`.
- **Dependencies:** `T1.1`, `T1.2`.
- **Acceptance Criteria:**
  - Zero Flutter or Drift imports in `lib/domain/`.
  - All monetary fields are `int` piastres; all calendar dates are `'YYYY-MM-DD'` (or value type).
- **Required Tests:** Unit tests for model equality/immutability helpers if implemented.

### `T2.2` — `CycleScheduleCalculator`
- **Objective:** Implement pure Dart cycle expiration, calendar-month alignment, skipped-month detection, and `due_day` → `due_date` resolution.
- **Scope:**
  - Expiration check: `localToday > cycle.endDate` (`00:00` local time after inclusive `end_date`).
  - Post-first-cycle gap detection: early-ending first cycle expired while `localToday` is still in that same calendar month (`0` active cycles).
  - Subsequent cycle bounds: `YYYY-MM-01` to last day of `localToday`'s calendar month (no fixed 30-day duration, no custom date carry-over, Feb `28`/`29`).
  - Skipped-month awareness: never produces intermediate cycles for missed months.
  - Occurrence `due_date` resolution from `due_day` (`1–31`): clamp to target month's last day; for custom first cycle only, fallback to `cycle.endDate` if outside `[startDate, endDate]`; never mutates template `due_day`.
- **Dependencies:** `T1.2`, `T2.1`.
- **Acceptance Criteria:**
  - Handles `Dec 15–Dec 20` → gap `Dec 21–Dec 31` → `Jan 1–Jan 31` → `Feb 1–Feb 28/29`.
  - Handles returning in `April` after missing `Feb` & `Mar` → `April 1–April 30` only.
- **Required Tests:** Pure Dart unit tests covering all cycle progression, gap, leap-year, skipped-month, and `due_day` clamping/first-cycle fallback scenarios.

### `T2.3` — `FinancialCalculator`
- **Objective:** Implement all pure Dart financial formulas and summary aggregations.
- **Scope:**
  - `WalletBalance = OpeningBalance + EarnedIncome + CarriedBalance - PaidExpenses` (negative `WalletBalance` allowed).
  - Per-occurrence `PaidAmount`, `RemainingAmount = MAX(ExpectedAmount - PaidAmount, 0)` (overpayment floored at `0`), and `PendingObligations` summed per occurrence for `status == pending`.
  - `SafeToSpend = WalletBalance - PendingObligations` (negative allowed).
  - `DailyAverage = (SafeToSpend / RemainingDays).round()` (nearest piastre via standard Dart `.round()`, including negative values; `RemainingDays` includes today).
  - `IncomeSummary` (earned `income` only grouped by source; `OpeningBalance` & `CarriedBalance` separate).
  - `ExpenseSummary` (`variable_expense` + `fixed_payment` via `fixed_occurrences.category_id`, largest-remainder percentage rounding summing to `100%`, empty list / `"No expenses yet"` at `0`).
- **Dependencies:** `T1.2`, `T2.1`.
- **Acceptance Criteria:**
  - Overpaying one fixed occurrence never reduces `PendingObligations` of another occurrence.
  - Skipped occurrences contribute `0` to `PendingObligations` while preserving prior `fixed_payment` amounts in `PaidExpenses`.
  - Largest-remainder percentages always sum to exactly `100` when total expenses `> 0`.
- **Required Tests:** Comprehensive pure Dart unit tests for every formula, negative `WalletBalance` / `SafeToSpend` / `DailyAverage`, `.5` piastre rounding, overpayment, partial payment, skip-after-partial-payment, and largest-remainder rounding.

> **Git Commit Checkpoint 2:** `feat(domain): add immutable models, CycleScheduleCalculator, and FinancialCalculator with unit tests`

---

## Epic 3 — Drift Database Schema, Seeding, DI & Router Shell

### `T3.1` — Drift 5-Table Schema & Constraints
- **Objective:** Implement `AppDatabase` with Drift matching `DATABASE_DESIGN.md`.
- **Scope:**
  - Define tables: `cycles` (with `dates_locked`, `closed_at`, `CHECK(start_date <= end_date)`, status/closed_at consistency `CHECK`), `categories` (`kind` `CHECK`, `is_default`, `is_archived`), `fixed_templates` (`CHECK(default_amount > 0)`, `due_day BETWEEN 1 AND 31`), `fixed_occurrences` (`CHECK(expected_amount > 0)`, `CHECK(status IN ('pending', 'paid', 'skipped'))`, `UNIQUE(template_id, cycle_id)`), `transactions` (`CHECK(amount > 0)`, type-specific `CHECK` for `category_id`/`occurrence_id`).
  - Configure `PRAGMA foreign_keys = ON` in `MigrationStrategy.beforeOpen` and `ON DELETE RESTRICT` on all FKs.
  - Create partial unique indexes (`cycles(status) WHERE status = 'active'`, `transactions(type) WHERE type = 'opening_balance'`), `UNIQUE(start_date)` on `cycles`, `UNIQUE(kind, name COLLATE NOCASE)` on `categories`, and lookup indexes (`DATABASE_DESIGN.md` §8).
  - Run `build_runner` to generate Drift `.g.dart` code.
- **Dependencies:** `T1.1`, `T1.2`.
- **Acceptance Criteria:**
  - Generated schema enforces all `CHECK`, `UNIQUE`, partial `UNIQUE`, `COLLATE NOCASE`, and `FK RESTRICT` constraints at SQLite runtime.
- **Required Tests:** Drift `NativeDatabase.memory()` tests verifying constraint enforcement (duplicate active cycle rejected, duplicate `opening_balance` rejected, case-insensitive duplicate category rejected, `default_amount <= 0` rejected, invalid `transactions` type/column combination rejected, `ON DELETE RESTRICT` blocks deleting referenced rows).

### `T3.2` — Default Category Seeding & Migration Strategy
- **Objective:** Implement `onCreate` default seeding and `schemaVersion = 1` migration test harness.
- **Scope:**
  - Seed default `income_source`s (`Salary`, `Freelance`, `Allowance`, `Gift`, `Other`) and `expense` categories (`Food`, `Transportation`, `Shopping`, `Entertainment`, `Education`, `Health`, `Bills`, `Other`) with `is_default = true`, `is_archived = false` inside `onCreate`.
  - Wire step-by-step `onUpgrade` scaffold (no destructive recreation).
- **Dependencies:** `T3.1`.
- **Acceptance Criteria:**
  - Fresh DB creation seeds all `5` income sources and `8` expense categories exactly once.
- **Required Tests:** Drift in-memory `onCreate` seeding test + schema verification test baseline.

### `T3.3` — `GetIt` Composition Root & `go_router` Shell
- **Objective:** Set up dependency injection and `go_router` navigation skeleton.
- **Scope:**
  - Centralize `GetIt` registration and dependency composition in `core/di/service_locator.dart` (`AppDatabase`, `Clock` → `core/time/system_clock.dart`, and repositories).
  - Configure `go_router` (`core/router/app_router.dart`) with `StatefulShellRoute.indexedStack` for `/home`, `/transactions`, `/fixed-expenses`, plus placeholder routes for `/onboarding`, `/transactions/add`, `/transactions/:id`, `/fixed-expenses/templates/form`, `/cycles/history`. Ensure `go_router` and `BlocProvider` creation follow the centralized `service_locator.dart` composition-root approach.
  - Add `Material 3` app theme (`core/theme/app_theme.dart`).
- **Dependencies:** `T1.2`, `T3.1`.
- **Acceptance Criteria:**
  - No `GetIt` calls inside Widgets or Cubits; `BlocProvider` resolves dependencies at route/feature boundaries.
  - `go_router` `redirect` performs zero DB writes.
- **Required Tests:** Widget smoke test verifying `MaterialApp.router` builds cleanly with `StatefulShellRoute.indexedStack` tabs.

> **Git Commit Checkpoint 3:** `feat(data): implement Drift 5-table schema, seeding, GetIt DI, and go_router shell`

---

## Epic 4 — Category & Budget Cycle Repositories + Reconciliation

### `T4.1` — `CategoryRepository`
- **Objective:** Implement CRUD, archiving, and unused-only deletion for categories and income sources.
- **Scope:**
  - `watchCategories(kind, {includeArchived})`, `createCategory`, `renameCategory`, `setArchived`, `deleteIfUnused`.
  - Enforce case-insensitive uniqueness (`DuplicateCategoryException`), allow renaming/archiving/unused-deletion for both custom and default seeded items, and block deletion when referenced by `transactions`, `fixed_templates`, or `fixed_occurrences` (`ReferencedEntityException`).
- **Dependencies:** `T2.1`, `T3.1`, `T3.2`.
- **Acceptance Criteria:**
  - Archived categories are excluded from active pickers (`includeArchived: false`) while remaining readable in historical/template lookups.
- **Required Tests:** Drift in-memory tests for create, case-insensitive duplicate rejection, rename, archive filtering, and unused-only delete vs. referenced rejection.

### `T4.2` — `CycleRepository` Lifecycle Reconciliation & Queries
- **Objective:** Centralize automatic cycle expiration, skipped-month handling, gap state, and occurrence generation.
- **Scope:**
  - `reconcileIfNeeded()` inside a single atomic Drift `transaction` using injected `Clock`:
    - Close expired active cycle (`status = 'closed'`, `closed_at = clock.nowUtcMs()`).
    - Never create `carried_balance` rows (`BR-18`).
    - Never create `cycles`, `fixed_occurrences`, or `transactions` rows for skipped months (`BR-17`).
    - Leave `0` active cycles during post-first-cycle gap; create calendar-aligned cycle (`YYYY-MM-01` to month-end) + `fixed_occurrences` for active `fixed_templates` (`is_active = 1`) when in a valid subsequent month.
  - `watchActiveCycle()`, `getActiveCycle()`, `watchClosedCycles()`, `getCycleById()`.
- **Dependencies:** `T2.2`, `T3.1`, `T3.2`.
- **Acceptance Criteria:**
  - Repeated calls to `reconcileIfNeeded()` are idempotent (`BR-16`).
  - Occurrences use `CycleScheduleCalculator` for `due_date` clamping without modifying `fixed_templates.due_day`.
- **Required Tests:** Drift in-memory tests covering: valid active cycle no-op, expiration at `00:00` next day, post-first-cycle gap (`0` active cycles), returning after 2+ skipped months (only current month created), idempotency on double-call, and `fixed_occurrences` generation.

### `T4.3` — First-Cycle Creation, Pre-Transaction Date Editing & App Lifecycle Bootstrap
- **Objective:** Implement first-cycle creation, `dates_locked` date editing, and startup/resume reconciliation triggers.
- **Scope:**
  - `CycleRepository.createFirstCycle(startDate, endDate, openingBalancePiastres, ...)` enforcing `startDate <= localToday`, `startDate <= endDate`, inserting `opening_balance` and setting `dates_locked = true` only when `openingBalancePiastres > 0`, and generating initial `fixed_occurrences`.
  - `CycleRepository.updateFirstCycleDates(cycleId, startDate, endDate)` enforcing `cycle.status == active`, `dates_locked == false`, `startDate <= localToday`, `startDate <= endDate`.
  - App bootstrap Cubit + `AppLifecycleListener` (`onResume`) calling `CycleRepository.reconcileIfNeeded()` and exposing startup state (`needsOnboarding` vs. `ready`) to `go_router`.
- **Dependencies:** `T4.2`, `T3.3`.
- **Acceptance Criteria:**
  - `0 EGP` Opening Balance creates no `opening_balance` row and leaves `dates_locked == false`.
  - `> 0 EGP` Opening Balance sets `dates_locked == true` permanently.
- **Required Tests:** Drift in-memory tests (`createFirstCycle` with `0` vs `> 0`, `updateFirstCycleDates` allowed when unlocked, rejected when `dates_locked == true` or `startDate > localToday`) + Bootstrap Cubit tests with `bloc_test`.

> **Git Commit Checkpoint 4:** `feat(cycles): implement CategoryRepository, CycleRepository reconciliation, first-cycle setup, and lifecycle hooks`

---

## Epic 5 — Transaction Repository (Inflows & Variable Expenses)

### `T5.1` — `TransactionRepository`
- **Objective:** Implement reactive reads and atomic CRUD for `opening_balance`, `income`, `carried_balance`, and `variable_expense`.
- **Scope:**
  - `watchTransactionsForCycle(cycleId)`, `getTransactionById(id)`.
  - `addIncome`, `addVariableExpense`, `addCarriedBalance` (multiple allowed):
    - Call `CycleRepository.reconcileIfNeeded()` before mutating.
    - Throw `NoActiveCycleException` if `0` active cycles exist (gap state).
    - Validate `amount > 0` and `activeCycle.startDate <= date <= MIN(activeCycle.endDate, clock.localToday())`.
    - Never block on negative `SafeToSpend` or negative `WalletBalance` (`BR-12`, `OD-07`).
    - Set `cycles.dates_locked = true` atomically on insert.
  - `updateTransaction` & `deleteTransaction` (supporting `income`, `variable_expense`, `carried_balance`, and `opening_balance`):
    - Reject mutations on closed cycles (`ClosedCycleException`, `BR-10`).
    - Deleting a transaction never resets `cycles.dates_locked`.
    - Editing `opening_balance` to `0` deletes the row rather than storing `0` (or throws `InvalidTransactionException` if `<= 0`, while delete handles removal).
- **Dependencies:** `T4.1`, `T4.2`, `T4.3`.
- **Acceptance Criteria:**
  - Inserting a transaction permanently locks first-cycle dates even after deleting all transactions.
  - Transactions outside `[startDate, MIN(endDate, localToday)]` are rejected.
- **Required Tests:** Drift in-memory tests for all 4 transaction types, `dates_locked` permanence after delete, `Clock` date-bounds enforcement, negative `WalletBalance` allowance, gap rejection (`NoActiveCycleException`), and closed-cycle rejection (`ClosedCycleException`).

> **Git Commit Checkpoint 5:** `feat(transactions): implement TransactionRepository with date bounds, permanent date locking, and tests`

---

## Epic 6 — Fixed Expenses Repository & Feature UI

### `T6.1` — `FixedExpenseRepository` (Templates)
- **Objective:** Implement fixed template CRUD, toggling, and unused-only deletion.
- **Scope:**
  - `watchTemplates()`, `createTemplate` (`defaultAmount > 0`, `due_day` optional `1–31`), `updateTemplate` (never modifies existing `fixed_occurrences`, `BR-15`), `setTemplateActive`, `deleteTemplateIfUnused` (allowed only if zero `fixed_occurrences` exist; otherwise throws `ReferencedEntityException`).
  - Creating or re-enabling a template mid-cycle never generates a current-cycle occurrence.
- **Dependencies:** `T4.1`, `T4.2`.
- **Acceptance Criteria:**
  - Editing/disabling/re-enabling a template leaves current-cycle `fixed_occurrences` untouched.
  - Deleting a referenced template fails cleanly; deleting an unreferenced template succeeds.
- **Required Tests:** Drift in-memory tests for `default_amount > 0`, no retroactive occurrence creation, `BR-15` snapshot preservation, and unused-only deletion.

### `T6.2` — `FixedExpenseRepository` (Occurrences, Payments, Skip & Un-Skip)
- **Objective:** Implement occurrence watching and atomic payment/skip/un-skip transitions.
- **Scope:**
  - `watchOccurrencesWithPaid(cycleId)` joining/aggregating `fixed_payment` totals per occurrence.
  - `recordPayment(occurrenceId, amount, date, note)`: pre-write `reconcileIfNeeded()`, `ClosedCycleException`/`NoActiveCycleException` guard, `amount > 0`, `Clock` date bounds, allow overpayment, insert `fixed_payment`, recompute `paid`, set `status = 'paid'` if `paid >= expectedAmount` else `'pending'`, set `cycles.dates_locked = true`.
  - `editPayment` & `deletePayment` (for `fixed_payment`): pre-write reconciliation, active-cycle check, recompute `paid` and sync `status` (`'pending'` ↔ `'paid'`) atomically (never unlocking `dates_locked`).
  - `skipOccurrence` (preserves prior payments in `transactions`, sets `'skipped'`) and `unskipOccurrence` (restores `'pending'` or `'paid'` based on `paid` vs `expectedAmount`).
- **Dependencies:** `T5.1`, `T6.1`.
- **Acceptance Criteria:**
  - Partial payment (`700/1000`) keeps status `'pending'`.
  - Overpayment (`1200/1000`) records full `1200` in `transactions` and sets status `'paid'`.
  - Deleting a payment from a `'paid'` occurrence reverts status to `'pending'`.
  - Skip-then-un-skip restores accurate status from `paid` vs `expectedAmount`.
- **Required Tests:** Drift in-memory tests covering full pay, partial pay, overpayment, `fixed_payment` edit/delete status reversion, skip after partial payment, un-skip, and closed-cycle immutability.

### `T6.3` — `FixedExpensesCubit` & Fixed Expenses Tab UI
- **Objective:** Build the Fixed Expenses tab, template form, and payment/skip UI.
- **Scope:**
  - `FixedExpensesCubit` (constructor-injected `FixedExpenseRepository`, `CategoryRepository`, `CycleRepository`, `Clock`; subscribes to `watch()` streams).
  - UI: Current cycle obligations section (`Pending`, `Paid`, `Skipped` badges, remaining amount, `due_date`, Pay / Partial Pay / Overpay modal, Skip / Un-skip actions) + Templates section (list, Add/Edit template form with `default_amount > 0` & optional `due_day` `1–31`, active switch, unused-only delete button with clear explanation when disabled-only).
- **Dependencies:** `T1.3`, `T3.3`, `T6.1`, `T6.2`.
- **Acceptance Criteria:**
  - UI contains zero financial formulas or `GetIt` calls; respects no-active-cycle gap (disables payment/skip actions when no active cycle exists).
- **Required Tests:** `bloc_test` for `FixedExpensesCubit` + focused widget tests for pay/partial-pay/skip/un-skip and template creation/disable/delete.

> **Git Commit Checkpoint 6:** `feat(fixed-expenses): implement FixedExpenseRepository, FixedExpensesCubit, and Fixed Expenses UI`

---

## Epic 7 — Onboarding, Financial Entry Forms & Category Management

### `T7.1` — `OnboardingCubit` & Onboarding Flow UI
- **Objective:** Implement first-time user onboarding and first cycle setup.
- **Scope:**
  - `OnboardingCubit` (constructor-injected `CycleRepository`, `CategoryRepository`, `Clock`).
  - Screens: Welcome screen → Create First Cycle (`start_date <= localToday`, prefilled editable month-end `end_date`, `start_date <= end_date`) → Opening Balance (`>= 0`, `0 EGP` allowed) → Optional initial income sources & fixed expense templates → navigates to `/home`.
- **Dependencies:** `T1.3`, `T4.1`, `T4.3`, `T6.1`.
- **Acceptance Criteria:**
  - Completing onboarding with `0 EGP` or `> 0 EGP` lands immediately on `/home` with accurate initial state.
- **Required Tests:** `bloc_test` for `OnboardingCubit` + widget test for onboarding form validation (`start_date > localToday`, `start_date > end_date`, prefilled month-end).

### `T7.2` — Add / Edit Income, Variable Expense & Carried Balance Forms
- **Objective:** Build the shared transaction entry/edit forms and `TransactionFormCubit`.
- **Scope:**
  - `TransactionFormCubit` supporting create & edit for `income`, `variable_expense`, and `carried_balance` (plus edit/delete for `opening_balance`).
  - Inline creation of new `income_source` or `expense` category directly from the form (`FR-02.1`, `FR-03.2`).
  - 2-decimal piastres input validation, `Clock`-bounded date picker (`[start_date, MIN(end_date, local_today)]`), and non-blocking behavior on negative `SafeToSpend` / `WalletBalance`.
- **Dependencies:** `T1.3`, `T4.1`, `T5.1`.
- **Acceptance Criteria:**
  - Inline category creation immediately selects the newly created category.
  - Archived categories do not appear in new-entry pickers.
- **Required Tests:** `bloc_test` for `TransactionFormCubit` + widget tests for Add Income, Add Variable Expense, Add Carried Balance, and inline category creation.

### `T7.3` — Category & Income Source Management Sheet/Screen
- **Objective:** Provide UI to create, rename, archive/unarchive, and delete unused categories/sources.
- **Scope:**
  - Implemented in `features/categories/` (`CategoryManagementCubit` + `CategoryManagementSheet`), accessible from entry forms or category picker management action; handles `DuplicateCategoryException` and `ReferencedEntityException` cleanly.
- **Dependencies:** `T4.1`, `T7.2`.
- **Acceptance Criteria:**
  - Default seeded and custom categories follow identical rename, archive, and unused-only delete rules.
- **Required Tests:** Focused widget test for rename, archive, and referenced-delete error feedback.

> **Git Commit Checkpoint 7:** `feat(entry): implement Onboarding, Income/Expense/Carried Balance forms, and Category management`

---

## Epic 8 — Financial Dashboard (5-Second Rule)

### `T8.1` — `DashboardCubit`
- **Objective:** Build reactive Dashboard state combining active cycle, transactions, occurrences, and categories via `FinancialCalculator`.
- **Scope:**
  - `DashboardCubit` (constructor-injected `CycleRepository`, `TransactionRepository`, `FixedExpenseRepository`, `CategoryRepository`, `Clock`).
  - Combines Drift `watch()` streams into immutable `DashboardState`:
    - **Active Cycle State:** `WalletBalance`, `SafeToSpend`, `DailyAverage`, `RemainingDays`, cycle dates, `datesLocked`, `Pending` fixed occurrences, `IncomeSummary` (earned income by source + separate Opening/Carried Balance), `ExpenseSummary` (simple breakdown with largest-remainder percentages or `"No expenses yet"`).
    - **No-Active-Cycle Gap State:** Next cycle start date (`YYYY-MM-01`), disabled transaction actions, no active-cycle `DailyAverage`.
- **Dependencies:** `T2.3`, `T4.2`, `T5.1`, `T6.2`.
- **Acceptance Criteria:**
  - Any transaction or occurrence mutation updates `DashboardState` reactively with zero stored balances.
- **Required Tests:** `bloc_test` for `DashboardCubit` (with in-memory Drift DB) covering active cycle updates, negative `SafeToSpend` / `WalletBalance` / `DailyAverage`, and no-active-cycle gap state.

### `T8.2` — Home Dashboard UI
- **Objective:** Implement the 5-Second Rule Dashboard screen.
- **Scope:**
  - Visually prominent `SafeToSpend` card, `WalletBalance`, `DailyAverage` (clearly displaying negative values, never `0`-substituted), cycle date header (tappable to edit first-cycle dates when `dates_locked == false`), Historical Cycles button, Quick Actions (`Add Income`, `Add Expense`, plus `Carried Balance` access — disabled during gap state), Pending Fixed Expenses list with quick Pay/Skip actions, Income Summary, and simple Expense Summary breakdown (totals + percentages, `"No expenses yet"` at `0`, no interactive chart drill-down).
- **Dependencies:** `T1.3`, `T3.3`, `T8.1`, `T6.3`, `T7.2`.
- **Acceptance Criteria:**
  - Gap state clearly displays next cycle start date and disables financial transaction creation.
  - Negative `WalletBalance`, `SafeToSpend`, and `DailyAverage` render clearly with negative formatting.
- **Required Tests:** Focused widget tests for active Dashboard, negative balance display, `dates_locked` tap-to-edit visibility, and no-active-cycle gap state.

> **Git Commit Checkpoint 8:** `feat(dashboard): implement DashboardCubit and 5-Second Rule Home UI`

---

## Epic 9 — Transactions Tab & Historical Cycles

### `T9.1` — `TransactionsCubit`, Transactions Tab & Transaction Details UI
- **Objective:** Implement the chronological Transactions list with `All` / `Income` / `Expenses` filters and active-cycle Edit/Delete.
- **Scope:**
  - `TransactionsCubit` subscribing to active cycle + transactions + occurrences + categories.
  - Filters: `All` (all 5 types), `Income` (earned `income` only — `opening_balance` and `carried_balance` excluded from `Income`), `Expenses` (`variable_expense` + `fixed_payment`).
  - `fixed_payment` items display linked `fixed_occurrence.name_snapshot` and category (`fixed_occurrences.category_id`).
  - Transaction Details screen with Edit and Delete actions (for `opening_balance`, `income`, `carried_balance`, `variable_expense`, and `fixed_payment`); disabled/hidden for closed cycles.
  - First-cycle pre-transaction date edit dialog/sheet triggered from Dashboard (`dates_locked == false`).
- **Dependencies:** `T1.3`, `T3.3`, `T5.1`, `T6.2`, `T7.2`.
- **Acceptance Criteria:**
  - `Income` filter shows only `income`; `opening_balance` and `carried_balance` appear in `All` only.
  - Editing/deleting `fixed_payment` updates both Transactions and Fixed Expenses tabs reactively.
- **Required Tests:** `bloc_test` for `TransactionsCubit` filtering & mapping + widget tests for filter chips, `fixed_payment` display, and edit/delete actions.

### `T9.2` — `HistoricalCyclesCubit` & Historical Cycles Screen
- **Objective:** Implement read-only historical closed cycles viewer accessed from Dashboard.
- **Scope:**
  - `HistoricalCyclesCubit` loading closed cycles, computing `HistoricalCycleSummary` via `FinancialCalculator`, and loading read-only transaction list for a selected closed cycle.
  - UI displaying closed cycle list and cycle detail view (summary + read-only transactions) with zero mutation controls.
- **Dependencies:** `T2.3`, `T3.3`, `T4.2`, `T5.1`.
- **Acceptance Criteria:**
  - No add, edit, delete, pay, or skip actions are available on historical cycles (`BR-10`).
- **Required Tests:** `bloc_test` for `HistoricalCyclesCubit` + widget test verifying read-only rendering and absence of edit/delete buttons.

> **Git Commit Checkpoint 9:** `feat(history): implement Transactions tab, Transaction Details, and read-only Historical Cycles`

---

## Epic 10 — End-to-End Integration, Migration Verification & MVP Polish

### `T10.1` — End-to-End Integration Tests
- **Objective:** Verify complete multi-screen user journeys against an in-memory/test Drift database and injected `Clock`.
- **Scope:**
  - Journey 1: Onboarding (custom first cycle `Dec 15–Dec 20`, `Opening Balance > 0` locking dates) → Add Income & Variable Expense → Partial & Overpay Fixed Expense → Skip & Un-skip → Edit/Delete `fixed_payment`.
  - Journey 2: `Clock` advances to `Dec 21` (`00:00` expiration) → Reconcile closes cycle 1 (`dates_locked` & read-only) and enters no-active-cycle gap (`Dec 21–Dec 31`, transaction creation disabled).
  - Journey 3: `Clock` advances to `April 10` (skipping `Jan`/`Feb`/`Mar` or `Feb`/`Mar`) → Reconcile creates only current month (`April 1–April 30`) with fresh occurrences and zero skipped-month records/auto-carry-forward → Add manual `Carried Balance` → Verify Historical Cycles read-only.
- **Dependencies:** `T8.2`, `T9.1`, `T9.2`.
- **Acceptance Criteria:**
  - All end-to-end journeys pass deterministically with controlled `Clock` transitions.
- **Required Tests:** Integration test suite covering Journeys 1–3.

### `T10.2` — Migration Verification, Static Analysis & MVP Release Check
- **Objective:** Finalize Drift migration verification, run full test suite, and polish MVP edge states.
- **Scope:**
  - Verify Drift schema verification / migration test setup and `PRAGMA foreign_keys = ON`.
  - Run `flutter analyze` and full `flutter test` suite with zero warnings/failures.
  - Verify Android build (`flutter build apk --debug`) and check 5-Second Rule visual hierarchy, empty states (`"No expenses yet"`, no pending obligations), and negative-value readability.
- **Dependencies:** `T10.1`.
- **Acceptance Criteria:**
  - Zero analyzer issues, 100% passing unit/DB/Cubit/widget/integration tests, and clean Android debug build.
- **Required Tests:** Full `flutter test` + `flutter analyze` + debug build verification.

> **Git Commit Checkpoint 10:** `test: add end-to-end integration tests, migration checks, and finalize MVP`
