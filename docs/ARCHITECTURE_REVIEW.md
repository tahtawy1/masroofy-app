# Masroofy — Technical Architecture Review

**Reviewed Documents:**
- `docs/TECHNICAL_ARCHITECTURE.md`
- `docs/DATABASE_DESIGN.md`
- `docs/FINANCIAL_LOGIC.md`
- `docs/DATA_FLOW.md`
- `docs/PRD.md`
- `docs/BUSINESS_RULES.md`

> **Scope & Policy:** Pre-implementation architectural evaluation for a solo Flutter developer building the local-first Masroofy MVP. No application code or existing documentation was modified, and no unresolved product decisions are assumed.

---

## 1. Overall Assessment

The core technical foundation is **well-suited for a solo Flutter MVP**: Flutter + Material 3 + Drift/SQLite + `go_router` + integer piastres + derived (non-stored) financial balances + pure Dart financial logic + `onUpgrade` migrations are sound, pragmatic choices.

However, the architecture is **not yet ready for implementation** due to four blocking gaps:
1. **Severe documentation drift:** `FINANCIAL_LOGIC.md` and `DATA_FLOW.md` still describe the obsolete Cycle Closing screen, automatic carry-forward, `source_cycle_id`, and single-table `fixed_occurrence` model, contradicting the updated `PRD.md`, `BUSINESS_RULES.md`, and `DATABASE_DESIGN.md`.
2. **Unresolved core technical choices:** State management (`Riverpod` vs. `Cubit`), dependency injection, reactive stream wiring, `go_router` shell/redirect structure, and error-handling conventions are not decided.
3. **Undefined cycle reconciliation & time-boundary architecture:** There is no architectural specification for *when* and *where* automatic cycle expiration (`00:00` local time), skipped-month handling, and the no-active-cycle gap are executed safely across app launch, background resume, and midnight rollover.
4. **Feature-boundary mismatch:** `TECHNICAL_ARCHITECTURE.md` treats `wallet` and `safe_to_spend` as separate feature modules alongside `budget_cycle`, `income`, `expenses`, and `dashboard`, which encourages unnecessary boilerplate and circular dependencies for what are actually pure domain calculations.

---

## 2. Critical Issues (Must Resolve Before Implementation)

### A-01 — Contradictions Across `FINANCIAL_LOGIC.md`, `DATA_FLOW.md`, and Approved Specs
- **Affected Docs:** `FINANCIAL_LOGIC.md` (§4.2, §6, §8), `DATA_FLOW.md` (§3.1, §3.2, §3.4, §3.6, §4, §5) vs. `PRD.md`, `BUSINESS_RULES.md`, `DATABASE_DESIGN.md`.
- **Contradictions Found:**
  1. `FINANCIAL_LOGIC.md` and `DATA_FLOW.md` still specify the **removed** manual Cycle Closing screen, `0 <= CarryForwardAmount <= WalletBalance`, automatic full-balance carry-forward, `next_cycle_id`, `carried_forward_amount`, and `source_cycle_id`.
  2. `DATA_FLOW.md` still references `fixed_occurrence` inside `transactions` and `parent_id`, contradicting the 5-table `DATABASE_DESIGN.md` (`fixed_occurrences` + `transactions` with `occurrence_id`).
  3. `FINANCIAL_LOGIC.md` §4.2 still treats partial-payment status as `TBD` / `"Paid if PaidAmount > 0"`, contradicting `DATABASE_DESIGN.md` (`status IN ('pending', 'paid', 'skipped')` where partial payments remain `'pending'`).
  4. `FINANCIAL_LOGIC.md` and `DATA_FLOW.md` still reference `+1 calendar month` for the first cycle and unresolved multi-cycle chain-closing, contradicting calendar-month subsequent cycles and skipped-month rules.
- **Why It Matters:** Implementing from contradictory docs will produce mismatched repositories, state models, and tests.

### A-02 — Unresolved State Management & Dependency Injection Strategy
- **Affected Docs:** `TECHNICAL_ARCHITECTURE.md` (line 10: `Riverpod or Cubit (final choice pending)`), `DATA_FLOW.md` (§2, §5).
- **Problem:** No state management library, reactive update mechanism (Drift `watch()` streams vs. manual reload), or DI mechanism (`ProviderScope` vs. `RepositoryProvider` / `get_it`) has been chosen.
- **Why It Matters:** Every screen, controller, router guard, and test harness depends on this choice. Leaving it open blocks scaffolding the app structure.

### A-03 — Missing Cycle Reconciliation & Midnight-Boundary Architecture
- **Affected Docs:** `PRD.md` (`FR-01.3`, `FR-01.4`, `FR-01.5`), `BUSINESS_RULES.md` (`Budget Cycles`, `Skipped Cycles`), `DATABASE_DESIGN.md` (§7), `DATA_FLOW.md` (§3.1).
- **Problem:** Cycles expire at `00:00` local time on the day after `end_date` and must progress independently of app opens (skipping missed months without creating records). `DATA_FLOW.md` only mentions launch/resume checks and misses:
  - What happens if the user keeps the app open past `00:00` and submits a transaction at `00:05` (write guards must re-verify/reconcile before committing).
  - How `AppLifecycleListener` (`resumed`) and write-time guards invoke reconciliation idempotently without race conditions.
  - How an injected `Clock` (`DateTime Function()`) is used everywhere instead of raw `DateTime.now()` so `00:00` expiration, skipped months, and `RemainingDays` are deterministic and unit-testable.
  - How the **no-active-cycle gap** (e.g., Dec 21–Dec 31 after an early first cycle Dec 15–Dec 20) behaves in `DATA_FLOW.md` and `go_router` (since `BR-03` requires every transaction to belong to an active cycle).

### A-04 — Unresolved Product Rules That Block Domain & Repository Contracts
- **Affected Docs:** `DATABASE_DESIGN.md` (§10), `PRD_REVIEW.md`, `FINANCIAL_LOGIC.md` (§8).
- **Problem:** Several unapproved product decisions directly affect domain logic and Drift queries and must **not** be guessed during implementation:
  1. Overpayment (`paid > expected_amount`), independent `fixed_payment` editing/deletion, skip-after-partial-payment, and un-skipping.
  2. `due_day` clamping in short months, `default_amount` positivity (`> 0` vs `>= 0`), and mid-cycle template activation.
  3. Whether `0 EGP` Opening Balance writes a row (locking first-cycle dates) or omits it, and whether Opening Balance is editable.
  4. Whether `transactions.date` is bounded to `[cycle.start_date, cycle.end_date]` (and `<= local_today`).
  5. Whether Dashboard Expense Summary (`FR-05.4`) includes `fixed_payment`s alongside `variable_expense`s.
  6. Whether `WalletBalance` can become negative, and `DailyAverage` display when `SafeToSpend < 0` or no active cycle exists.
  7. Exact default seeded `categories` (`income_source` and `expense`) and `is_archived` / rename rules.

---

## 3. Important Improvements

### I-01 — Realign Feature Organization Around Real Modules (`TECHNICAL_ARCHITECTURE.md`)
- **Problem:** `TECHNICAL_ARCHITECTURE.md` lists 6 features: `budget_cycle`, `income`, `expenses`, `wallet`, `dashboard`, `safe_to_spend`.
- **Why Improve:** `wallet` and `safe_to_spend` are pure derived metrics (`WalletBalance`, `PendingObligations`, `SafeToSpend`, `DailyAverage`) rather than standalone screens or tables. Treating them as full feature folders causes unnecessary indirection and cross-feature coupling. Likewise, `categories`, `transactions` (unified chronological list), `onboarding`, and `historical_cycles` lack an explicit home.
- **Practical Fix:** Keep pure financial formulas (`wallet`, `safe_to_spend`, `daily_average`, `summaries`) in a lightweight shared `domain` / `financial_logic` module, and organize UI + state features around actual screens and data flows (`onboarding`, `dashboard`, `transactions` / `income` & `variable_expenses`, `fixed_expenses`, `budget_cycle` / `historical_cycles`).

### I-02 — Define Pure Domain Models Decoupled from Drift Table Classes
- **Problem:** `TECHNICAL_ARCHITECTURE.md` says *"Use immutable models where practical"* and *"Financial calculations must be testable independently"*, while `DATA_FLOW.md` says Financial Logic *"Receives raw cycle records (`cycles`, `categories`, `fixed_templates`, `transactions`)"*.
- **Why Improve:** Passing Drift-generated `DataClass` rows directly into financial calculation functions couples domain logic to database code-generation. Conversely, creating 3 duplicate model layers (`DriftRow` → `Dto` → `DomainEntity` → `UiModel`) is overkill for an MVP.
- **Practical Fix:** Define minimal immutable Dart domain models (e.g., `BudgetCycle`, `MoneyTransaction`, `FixedOccurrence`, `FixedTemplate`, `Category`) in the domain layer; have repositories map Drift rows directly to/from those models. Pure calculation functions take only those domain models—zero Flutter or Drift imports.

### I-03 — Specify Drift Partial Unique Indexes & `CHECK` Constraints Implementation
- **Problem:** `DATABASE_DESIGN.md` specifies `UNIQUE(status) WHERE status = 'active'`, `UNIQUE(type) WHERE type = 'opening_balance'`, `COLLATE NOCASE`, and table-level `CHECK` constraints, plus `PRAGMA foreign_keys = ON`.
- **Why Improve:** In Drift, `PRAGMA foreign_keys = ON` must be placed in `MigrationStrategy.beforeOpen`, and partial `WHERE` unique indexes / `COLLATE NOCASE` indexes require `@TableIndex` with custom SQL or `customStatement` in `onCreate`/`onUpgrade` rather than plain column `.unique()` annotations. Documenting this pattern prevents silent constraint omissions.

### I-04 — Define Input Validation & Error-Handling Boundaries
- **Problem:** No error-handling strategy is documented across `TECHNICAL_ARCHITECTURE.md` or `DATA_FLOW.md`.
- **Why Improve:** Without a standard pattern, validation checks (`amount > 0`, `start_date <= end_date`, closed-cycle immutability, duplicate category name `COLLATE NOCASE`, no active cycle during post-first-cycle gap) end up scattered across widgets and repositories with inconsistent failure handling.
- **Practical Fix:**
  - UI layer validates basic form syntax (required fields, positive numeric input, date order).
  - Domain/Repository layer validates business invariants inside transactions and throws small typed domain exceptions (e.g., `ClosedCycleException`, `NoActiveCycleException`, `DuplicateCategoryException`, `InvalidAmountException`) that controllers map to clear user-facing messages.

### I-05 — Define `go_router` Structure & Prevent Router-Driven DB Side Effects
- **Problem:** `TECHNICAL_ARCHITECTURE.md` lists `go_router` with no routing structure; `PRD.md` lists 3 main tabs (`Home`, `Transactions`, `Fixed Expenses`) plus supporting screens (`onboarding`, `forms`, `settings`, `transaction details`, plus Historical Cycles `FR-01.6`).
- **Practical Fix:**
  - Use `StatefulShellRoute.indexedStack` for the 3 bottom-navigation tabs (`Home`, `Transactions`, `Fixed Expenses`) and top-level/pushed routes for `onboarding`, `add/edit transaction`, `transaction details`, `fixed template form`, and `historical cycles`.
  - Run cycle reconciliation and onboarding-check **in app bootstrap / lifecycle controller** (providing an explicit loading/ready state to `go_router`), never inside `go_router`'s synchronous `redirect` callback.

### I-06 — Clarify Reactive Read Pipeline (Drift `watch()` Streams)
- **Problem:** `DATA_FLOW.md` marks the reactive update mechanism as `TBD`.
- **Practical Fix:** Use Drift's reactive `.watch()` / `.watchSingleOrNull()` streams in repositories for the active cycle, its `transactions`, and its `fixed_occurrences`, combined with pure Dart calculations in the state layer. This eliminates stale cached balances (`BR-13`) and automatically refreshes Dashboard, Transactions, and Fixed Expenses whenever any write commits.

### I-07 — Define a Tiered Testing Strategy (Including `Clock` Injection & Migration Tests)
- **Problem:** `TECHNICAL_ARCHITECTURE.md` states *"Write unit tests for financial logic"* and `DATABASE_DESIGN.md` mentions migration tests, but no overall test pyramid or testability hooks exist.
- **Practical Fix:**
  1. **Pure Dart unit tests (fastest, highest coverage):** Financial calculations (`WalletBalance`, `PendingObligations`, `SafeToSpend`, `DailyAverage`, summaries) and calendar/skipped-month date math using injected `Clock`.
  2. **Drift in-memory DB tests (`NativeDatabase.memory()`):** Test `PRAGMA foreign_keys = ON`, `CHECK` constraints, partial unique indexes, atomic cycle transitions, skipped-month non-creation, partial-payment status transitions (`pending` → `paid`), and `onUpgrade` schema verification.
  3. **Focused widget/controller tests:** Key user flows (onboarding, add income/expense, pay/skip fixed expense, negative `SafeToSpend` display, read-only closed cycle).

---

## 4. Unnecessary Complexity to Avoid (MVP Scope Guardrails)

For a solo developer shipping a 6-feature local-first MVP, avoid the following over-engineering traps:
1. **Do NOT create separate full feature layers for `wallet` and `safe_to_spend`:** Keep them as pure calculation functions/selectors over cycle data, not standalone repositories/controllers/screens.
2. **Do NOT introduce Clean Architecture ceremonial boilerplate:** Avoid 1-line `UseCase` classes (`AddIncomeUseCase` forwarding to `IncomeRepository.addIncome`) and abstract `IRepository` interfaces for every single table when Drift repositories can be tested directly with `NativeDatabase.memory()`.
3. **Do NOT implement a `settings` screen or minimum daily spending preference yet:** Deferred per `PRD_REVIEW.md` (`S-01`) unless explicitly prioritized back into MVP.
4. **Do NOT add SQLite `TRIGGER`s for closed-cycle immutability in v1 unless needed later:** Enforcing `cycle.status == 'active'` inside repository write transactions is simpler to read, test, and migrate with Drift.
5. **Do NOT implement background isolates/WorkManager jobs for `00:00` cycle expiration:** Because the app is local-first with no cloud sync or notifications, reconciling on app launch, app resume, and before mutations handles expiration and skipped months cleanly with zero background-execution complexity.

---

## 5. Missing Architectural Decisions

The following **technical** decisions (distinct from open product rules in `A-04`) are currently missing and should be locked before coding:
1. **State Management:** Choose **Riverpod** or **Cubit** (`TECHNICAL_ARCHITECTURE.md` line 10).
2. **Dependency Injection:** Choose `ProviderScope` (if Riverpod) vs. `RepositoryProvider` / `get_it` (if Cubit), including how `AppDatabase` and `Clock` are provided and overridden in tests.
3. **Concrete Project Folder Structure:** Finalize `lib/` organization (e.g., `core/` + `features/`).
4. **Reactive Update Pattern:** Confirm Drift `.watch()` streams vs. explicit state reload after writes.
5. **Routing Architecture:** Confirm `go_router` routes, `StatefulShellRoute` for the 3 tabs, and bootstrap loading/onboarding redirect handling.
6. **Domain Error & Validation Strategy:** Define standard exception/result types and how repository rejections map to UI feedback.
7. **Money Input/Formatting Helper Specification:** Define piastres ↔ EGP formatting and input parsing utility rules (once input precision—whole EGP vs. decimals—is confirmed).

---

## 6. Recommended Architecture for This MVP (Solo-Developer Practical Blueprint)

A lean **3-layer pragmatic architecture** (no unnecessary `UseCase` or multi-DTO ceremony):

```text
lib/
├── core/
│   ├── database/        # AppDatabase (Drift), tables, DAOs, migrations, PRAGMA foreign_keys = ON
│   ├── time/            # Clock abstraction (localToday, nowUtcMs) + calendar-month date helpers
│   ├── money/           # Integer piastres formatting/parsing helpers
│   ├── errors/          # Typed domain/repository exceptions
│   └── router/          # go_router config + StatefulShellRoute (Home, Transactions, Fixed Expenses)
├── domain/              # Pure Dart (ZERO Flutter/Drift imports)
│   ├── models/          # Immutable models: BudgetCycle, MoneyTransaction, FixedTemplate, FixedOccurrence, Category
│   └── calculators/     # FinancialCalculator (Wallet, PendingObligations, SafeToSpend, DailyAverage, Summaries)
│                        # CycleScheduleCalculator (expiration, calendar-aligned next cycle, skipped-month detection)
├── data/                # Repositories wrapping Drift transactions & .watch() streams
│   ├── cycle_repository.dart        # Reconciliation (launch/resume/pre-write), first cycle creation, date edits
│   ├── transaction_repository.dart  # Income, variable expense, opening_balance, carried_balance CRUD
│   ├── fixed_expense_repository.dart# Templates CRUD/disable, occurrences watch, pay/partial-pay/skip atomicity
│   └── category_repository.dart     # Seeded + custom categories/income sources
└── features/            # UI + Feature Controllers/Providers (Riverpod recommended)
    ├── onboarding/      # Welcome, first cycle dates, opening balance, optional initial sources/templates
    ├── dashboard/       # 5-Second Rule summary (Safe to Spend, Wallet, Daily Average, pending list, summaries)
    ├── transactions/    # Chronological list, add/edit/delete income, variable expense, carried balance
    ├── fixed_expenses/  # Templates management + current cycle occurrences (pay, partial pay, skip)
    └── historical_cycles/ # Read-only past cycle summaries (if included in v1 navigation)
```

### Why This Architecture Fits Masroofy Best
- **Recommended State Management + DI:** **Riverpod (`flutter_riverpod`)** is recommended for a solo Flutter developer here because it combines DI (`Provider` for `AppDatabase`, `Clock`, and repositories), reactive Drift stream composition (`StreamProvider` watching active cycle + transactions + occurrences → derived `DashboardSummary` via pure `FinancialCalculator`), and trivial test overrides (`ProviderContainer` + `NativeDatabase.memory()`) without extra DI packages. *(If the developer strongly prefers `flutter_bloc` / `Cubit`, use `RepositoryProvider` from `flutter_bloc` for DI and subscribe Cubits to repository `.watch()` streams—avoiding `UseCase` layers either way.)*
- **Single Source of Cycle Truth:** All cycle expiration (`00:00` local time), skipped-month skipping, and `fixed_occurrences` generation live in one atomic `CycleRepository.reconcileIfNeeded(clock.localToday())` transaction called on app startup, on `AppLifecycleListener.onResume`, and as a pre-check inside write methods.
- **No Duplicated Financial State:** UI never computes balances and DB never stores balances; Drift `.watch()` streams feed pure `FinancialCalculator` functions so every edit/delete updates all screens consistently (`BR-13`).

---

## 7. Prioritized List of Required Changes Before Implementation

1. **[P0 — Docs Alignment]** Sync `FINANCIAL_LOGIC.md` and `DATA_FLOW.md` with the approved `PRD.md`, `BUSINESS_RULES.md`, and 5-table `DATABASE_DESIGN.md` (remove Cycle Closing screen, auto carry-forward, `source_cycle_id`, and single-table `fixed_occurrence`; add `0` active-cycle gap, skipped months, and `pending`/`paid`/`skipped` status rules).
2. **[P0 — Product Decisions]** Resolve the remaining open product questions in `DATABASE_DESIGN.md` §10 (items #1–#7: overpayment/payment editing/skip-after-partial-payment, `due_day` & mid-cycle template rules, `0 EGP` Opening Balance & editability, transaction `date` bounds, Expense Summary scope for `fixed_payment`, negative `WalletBalance` & `DailyAverage` edge cases, default categories & `is_archived`), plus confirm the UI behavior during the post-first-cycle no-active-cycle gap and complete truncated `PRD.md` §8.1.
3. **[P0 — Core Technical Choices]** Finalize state management (`Riverpod` vs. `Cubit`), DI strategy, and update `TECHNICAL_ARCHITECTURE.md` feature modules (moving `wallet` and `safe_to_spend` into pure domain calculators rather than separate UI/data features).
4. **[P1 — Lifecycle & Routing Design]** Specify `CycleRepository.reconcileIfNeeded()` triggers (startup, resume, pre-write guard), injected `Clock` interface, and `go_router` shell/onboarding/no-active-cycle routes in `DATA_FLOW.md`.
5. **[P1 — Drift Constraints & Error Contract]** Confirm Drift implementation details for partial unique indexes, `COLLATE NOCASE` unique index, `PRAGMA foreign_keys = ON` in `beforeOpen`, and standard domain exception types + validation boundaries.
6. **[P2 — Test Plan Baseline]** Define the minimum pre-feature test checklist (pure Dart unit tests for `FinancialCalculator` and `CycleScheduleCalculator`, Drift in-memory constraint/transition/migration tests, and core widget flow tests).
