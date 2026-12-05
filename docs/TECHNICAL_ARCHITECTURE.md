# Masroofy — Technical Architecture

> **Status: APPROVED ARCHITECTURE — aligned with PRD, Business Rules, Database Design, and Architecture Review.**

## 1. Stack
- **Framework & Language:** Flutter, Dart
- **UI:** Material 3
- **Database:** Local SQLite via Drift (`PRAGMA foreign_keys = ON` in `beforeOpen`, reactive `watch()` streams, step-by-step `onUpgrade` migrations)
- **State Management:** Cubit / BLoC (`flutter_bloc`)
- **Dependency Injection:** `GetIt` (composition root only)
- **Routing:** `go_router` (`StatefulShellRoute.indexedStack` for the 3 main tabs)

---

## 2. Pragmatic 3-Layer Architecture

Masroofy uses a lean three-layer architecture (**Domain**, **Data**, **Features**) without unnecessary `UseCase` classes, unnecessary repository interfaces, or extra mapping layers.

### 2.1 `Domain` Layer (Pure Dart — zero Flutter or Drift imports)
- **Immutable Domain Models:** Plain immutable Dart models (`BudgetCycle`, `MoneyTransaction`, `FixedTemplate`, `FixedOccurrence`, `Category`, derived summary models) independent of Drift-generated classes.
- **Pure Financial & Schedule Calculators:**
  - `FinancialCalculator`: Computes `WalletBalance`, `PendingObligations`, `SafeToSpend`, `DailyAverage`, and Dashboard summaries.
  - `CycleScheduleCalculator`: Evaluates cycle expiration (`00:00` local time after inclusive `end_date`), calendar-month boundaries (`YYYY-MM-01` to month-end), and skipped months.
- **Time Abstraction (`Clock`):** `Clock` interface (`localToday`, `nowUtcMs`) and calendar helpers live in `domain/time/` for deterministic date/time evaluation across cycle reconciliation, `RemainingDays`, and unit tests. (`SystemClock` implementation lives in `core/time/`.)
- **Typed Domain Exceptions (`domain/exceptions/`):** Explicit exception types (e.g., `ClosedCycleException`, `NoActiveCycleException`, `LockedCycleDatesException`, `DuplicateCategoryException`, `ReferencedEntityException`, `InvalidTransactionException`) so validation and business invariants stay outside Widgets.

### 2.2 `Data` Layer (Drift + SQLite Repositories)
- Concrete repositories wrapping Drift DAOs, atomic DB transactions, and reactive `watch()` streams:
  - `CycleRepository`: Centralizes cycle lifecycle reconciliation (`reconcileIfNeeded`), first-cycle creation, first-cycle pre-transaction date editing, and historical cycle queries.
  - `TransactionRepository`: CRUD and `watch()` streams for `opening_balance`, `income`, `carried_balance`, and `variable_expense`.
  - `FixedExpenseRepository`: Template management, `fixed_occurrences` `watch()` streams, and atomic payment / partial-payment / skip transitions.
  - `CategoryRepository`: Seeded and custom `income_source` / `expense` categories.
- **Cycle Reconciliation Triggers:** `CycleRepository` reconciles expired cycles and skipped months **on app startup, on app resume (`AppLifecycleListener`), and before any financial mutation**. Background jobs are **not** used.

### 2.3 `Features` Layer (UI + Cubits)
- **Dependency Injection & Composition Root:**
  - `GetIt` registration and dependency composition are centralized in `core/di/service_locator.dart` (`AppDatabase`, `Clock` → `core/time/system_clock.dart`, and concrete repositories).
  - `go_router` (`core/router/app_router.dart`) and `BlocProvider` creation follow this composition-root approach: `BlocProvider` resolves repositories/dependencies at route or app boundaries and injects them into Cubits **through constructors**.
  - **Rule:** Never access `GetIt` directly inside Widgets or Cubits.
- **Feature Organization:**
  - `onboarding` — first-time setup, first cycle dates, Opening Balance, optional initial sources/templates.
  - `dashboard` — Home tab (`WalletBalance`, `SafeToSpend`, `DailyAverage`, cycle date area + `EditFirstCycleDatesSheet` when `dates_locked = false`, historical cycles entry, pending obligations, simple Expense Summary breakdown).
  - `transactions` — Transactions tab (`All`, `Income` [earned income only], `Expenses` filters; chronological list of all 5 transaction types; add/edit/delete).
  - `fixed_expenses` — Fixed Expenses tab (templates + current cycle `Pending` / `Paid` / `Skipped` occurrences, skip/un-skip, payment CRUD).
  - `categories` — Category & income source management sheet (`CategoryManagementCubit` + `CategoryManagementSheet`: create, rename, archive, unused-only delete).
  - `historical_cycles` — read-only closed cycle summaries + transactions accessed from Dashboard.
- **Simplification:** Do **not** create separate full feature modules for `wallet` or `safe_to_spend`; both are pure domain calculations surfaced by `dashboard`.

---

## 3. Routing (`go_router`)
- Use `StatefulShellRoute.indexedStack` for the three main navigation tabs:
  1. **Home** (`dashboard`)
  2. **Transactions** (`transactions`)
  3. **Fixed Expenses** (`fixed_expenses`)
- Supporting pushed/top-level routes: `onboarding`, transaction add/edit form, transaction details, fixed template form, and historical cycles (accessed from Dashboard). `Settings` and interactive chart drill-down are deferred beyond MVP.
- **Redirect Rule:** Cycle reconciliation runs in startup/lifecycle/repository flows, **never** inside `go_router` synchronous `redirect` callbacks.

---

## 4. Core Technical Principles
- Local-first only (no auth, no cloud sync, no background jobs).
- Strict separation of UI, state, domain logic, and persistence; no business invariants inside Widgets.
- Avoid duplicated financial state; all balances are derived from cycle records via Drift `watch()` streams and pure calculators.
- Use integer piastres (`1 EGP = 100 piastres`) for all monetary amounts.
- Use `'YYYY-MM-DD'` local calendar dates for cycle/transaction dates and UTC epoch milliseconds for audit timestamps.
- Implement one feature at a time; avoid unapproved features or premature abstractions.

---

## 5. Testing Strategy
1. **Pure Dart Unit Tests:** Test `FinancialCalculator`, `CycleScheduleCalculator`, and validation rules using injected `Clock` and immutable domain models.
2. **Drift In-Memory Database Tests (`NativeDatabase.memory()`):** Test `PRAGMA foreign_keys = ON`, `CHECK` constraints, partial unique indexes, `fixed_occurrences` status synchronization (`pending` / `paid` / `skipped`), atomic cycle reconciliation & skipped months, and `onUpgrade` schema migrations.
3. **Focused Widget / Cubit Tests:** Test Cubits (with repositories backed by in-memory Drift DB) and critical UI flows (onboarding, income/expense CRUD, partial/full/skip fixed expenses, negative `SafeToSpend` display, read-only closed cycles).
