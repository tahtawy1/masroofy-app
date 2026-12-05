# Masroofy — Database Design

> **Status: FINALIZED SCHEMA — aligned with all approved PRD, Business Rules, Architecture, and Open Decisions.**

## 1. Conventions
- **Engine & ORM:** Local SQLite managed by Drift.
- **Foreign Keys:** `PRAGMA foreign_keys = ON` **must** be executed in Drift's `MigrationStrategy.beforeOpen` on every database connection.
- **Money:** All monetary values are stored as `INTEGER` in **piastres** (`1 EGP = 100 piastres`). Inputs accept up to 2 decimal places; display formatting hides trailing `.00` (e.g., `25 EGP`, `25.50 EGP`).
- **Calendar Dates vs. Timestamps:**
  - Calendar dates (`cycles.start_date`, `cycles.end_date`, `transactions.date`, `fixed_occurrences.due_date`) are stored as ISO-8601 date-only `TEXT` (`'YYYY-MM-DD'`), interpreted in the device's **local calendar** to prevent UTC/DST off-by-one-day shifts at `00:00` expiration and in `RemainingDays`.
  - Audit timestamps (`closed_at`, `created_at`, `updated_at`) are stored as `INTEGER` (UTC epoch milliseconds).
- **Primary Keys:** Consistent `INTEGER` auto-incrementing primary keys (`INTEGER PRIMARY KEY` / Drift `autoIncrement()`) across all tables.
- **Derived Balances:** Wallet Balance, Pending Obligations, Safe to Spend, and Daily Average are **never stored** in the database; they are always computed from cycle records.

---

## 2. Tables (5-Table Normalized Design)

Separating non-monetary `fixed_occurrences` from cash-affecting `transactions` enforces clean `NOT NULL` and `CHECK` constraints, eliminates self-referential table overloading, and ensures `fixed_occurrences` do not interfere with transaction lists or `FR-01.2` first-transaction date locking.

### 2.1 `cycles`
Stores created active and closed budget cycles. **Skipped months never create rows in this table.**

| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `INTEGER` | PK, auto-increment |
| `start_date` | `TEXT` | NOT NULL, `'YYYY-MM-DD'`, `UNIQUE` |
| `end_date` | `TEXT` | NOT NULL, `'YYYY-MM-DD'`, `CHECK(start_date <= end_date)` |
| `status` | `TEXT` | NOT NULL, `CHECK(status IN ('active', 'closed'))` |
| `dates_locked` | `BOOLEAN` | NOT NULL (SQLite `0` / `1`, default `0`; set permanently to `1` when the first `transactions` row is inserted for this cycle; never reset to `0` on delete) |
| `closed_at` | `INTEGER` | NULL; UTC epoch ms; `CHECK((status = 'active' AND closed_at IS NULL) OR (status = 'closed' AND closed_at IS NOT NULL))` |
| `created_at` | `INTEGER` | NOT NULL, UTC epoch ms |
| `updated_at` | `INTEGER` | NOT NULL, UTC epoch ms |

- **Constraints & Indexes:**
  - Partial unique index: `UNIQUE(status) WHERE status = 'active'` — guarantees **at most one** active cycle (`0` or `1` row). Having `0` active cycles is valid during the gap between a first cycle that ends before month-end (e.g., Dec 15–Dec 20) and the start of the next calendar month (Jan 1).
  - `UNIQUE(start_date)` — prevents duplicate cycles starting on the same date; repository transactions also enforce non-overlapping `[start_date, end_date]` ranges and calendar-month alignment (`YYYY-MM-01` to month-end) for all cycles after the first cycle.
  - `closed_at` + `status` check enforces single-execution closing (`BR-16`).
  - Date editing applies **only to the first cycle** while `dates_locked = 0` (no financial transaction has ever been recorded for that cycle). Recording the first `transactions` row (including `opening_balance`) permanently sets `dates_locked = 1`; deleting that transaction later does **not** reset `dates_locked`. Subsequent cycles are strictly calendar-month aligned.

### 2.2 `categories`
Stores income sources and expense categories.

| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `INTEGER` | PK, auto-increment |
| `name` | `TEXT` | NOT NULL |
| `kind` | `TEXT` | NOT NULL, `CHECK(kind IN ('income_source', 'expense'))` |
| `is_default` | `BOOLEAN` | NOT NULL (SQLite `0` / `1`) |
| `is_archived` | `BOOLEAN` | NOT NULL (SQLite `0` / `1`) |
| `created_at` | `INTEGER` | NOT NULL, UTC epoch ms |
| `updated_at` | `INTEGER` | NOT NULL, UTC epoch ms |

- **Constraints & Indexes:**
  - `UNIQUE(kind, name COLLATE NOCASE)` — prevents case-variant duplicates (e.g., `'Food'` and `'food'`).

### 2.3 `fixed_templates`
Recurring fixed expense definitions. Remain active across skipped months without generating records for skipped months.

| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `INTEGER` | PK, auto-increment |
| `name` | `TEXT` | NOT NULL |
| `default_amount` | `INTEGER` | NOT NULL, piastres, `CHECK(default_amount > 0)` (zero-value templates are invalid) |
| `category_id` | `INTEGER` | NOT NULL, `FK → categories.id ON DELETE RESTRICT` |
| `due_day` | `INTEGER` | NULL; `CHECK(due_day IS NULL OR (due_day BETWEEN 1 AND 31))` |
| `is_active` | `BOOLEAN` | NOT NULL (SQLite `0` / `1`) |
| `created_at` | `INTEGER` | NOT NULL, UTC epoch ms |
| `updated_at` | `INTEGER` | NOT NULL, UTC epoch ms |

### 2.4 `fixed_occurrences`
Per-cycle snapshot of an active fixed expense template. Not a wallet transaction; never created for skipped months.

| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `INTEGER` | PK, auto-increment |
| `cycle_id` | `INTEGER` | NOT NULL, `FK → cycles.id ON DELETE RESTRICT` |
| `template_id` | `INTEGER` | NOT NULL, `FK → fixed_templates.id ON DELETE RESTRICT` |
| `category_id` | `INTEGER` | NOT NULL, `FK → categories.id ON DELETE RESTRICT` (snapshot of template category) |
| `name_snapshot` | `TEXT` | NOT NULL (snapshot of template name) |
| `expected_amount` | `INTEGER` | NOT NULL, piastres, `CHECK(expected_amount > 0)` |
| `due_date` | `TEXT` | NULL, `'YYYY-MM-DD'` (resolved calendar date for this cycle) |
| `status` | `TEXT` | NOT NULL, `CHECK(status IN ('pending', 'paid', 'skipped'))` (default `'pending'`) |
| `created_at` | `INTEGER` | NOT NULL, UTC epoch ms |
| `updated_at` | `INTEGER` | NOT NULL, UTC epoch ms |

- **Constraints & Indexes:**
  - `UNIQUE(template_id, cycle_id)` — guarantees at most one occurrence per template per cycle, preventing duplicate generation.
  - Index on `(cycle_id, status)` for Pending Obligations queries.

### 2.5 `transactions`
Stores all actual monetary inflows and outflows affecting Wallet Balance.

| Column | Type | Constraints / Notes |
| --- | --- | --- |
| `id` | `INTEGER` | PK, auto-increment |
| `cycle_id` | `INTEGER` | NOT NULL, `FK → cycles.id ON DELETE RESTRICT` |
| `type` | `TEXT` | NOT NULL, `CHECK(type IN ('opening_balance', 'income', 'carried_balance', 'variable_expense', 'fixed_payment'))` |
| `amount` | `INTEGER` | NOT NULL, piastres (`CHECK(amount > 0)`) |
| `category_id` | `INTEGER` | NULL, `FK → categories.id ON DELETE RESTRICT` |
| `occurrence_id` | `INTEGER` | NULL, `FK → fixed_occurrences.id ON DELETE RESTRICT` |
| `date` | `TEXT` | NOT NULL, `'YYYY-MM-DD'` |
| `note` | `TEXT` | NULL |
| `created_at` | `INTEGER` | NOT NULL, UTC epoch ms |
| `updated_at` | `INTEGER` | NOT NULL, UTC epoch ms |

- **Type-Specific Structural `CHECK` Constraint:**
  ```sql
  CHECK (
    (type IN ('income', 'variable_expense') AND category_id IS NOT NULL AND occurrence_id IS NULL) OR
    (type IN ('opening_balance', 'carried_balance') AND category_id IS NULL AND occurrence_id IS NULL) OR
    (type = 'fixed_payment' AND occurrence_id IS NOT NULL AND category_id IS NULL)
  )
  ```
- **Partial Unique Index for `opening_balance`:**
  - `UNIQUE(type) WHERE type = 'opening_balance'` — ensures at most one Opening Balance record exists across the database.
  - **No** uniqueness restriction on `carried_balance`: multiple `carried_balance` transactions are allowed per active cycle and can be edited or deleted while the cycle is active.

---

## 3. Transaction Types & Wallet Semantics

| `type` | Wallet Effect | Earned Income? | Linked Foreign Keys | Notes |
| --- | --- | --- | --- | --- |
| `opening_balance` | `+` | No (`BR-04`) | `cycle_id` only | Recorded during onboarding only when `> 0` (`0 EGP` is omitted); editable/deletable while first cycle is active; permanently sets `cycles.dates_locked = 1`. |
| `income` | `+` | Yes | `cycle_id`, `category_id` (`income_source`) | Regular earned income. |
| `carried_balance` | `+` | No (`BR-05`, `BR-18`) | `cycle_id` only | Manually added by user in active cycle; multiple allowed; editable/deletable while cycle is active; never auto-created. |
| `variable_expense` | `−` | N/A | `cycle_id`, `category_id` (`expense`) | Paid irregular expense. |
| `fixed_payment` | `−` | N/A | `cycle_id`, `occurrence_id` | Actual payment (full or partial) against a `fixed_occurrences` row; category derived from `fixed_occurrences.category_id`. |

---

## 4. Fixed Expense Occurrences & Partial Payments
- When an active cycle starts (onboarding or transition into a new calendar month), one `fixed_occurrences` row is created per active `fixed_templates` row (`is_active = 1`) with `status = 'pending'`, copying `default_amount`, `name`, `category_id`, and resolved `due_date`. Subsequent template edits never modify existing occurrences (`BR-15`). Creating a new template or re-enabling a disabled template during an active cycle must **not** insert a `fixed_occurrences` row into the current cycle (no retroactive generation); occurrences start from the next active cycle.
  - **Occurrence `due_date` Resolution:** `fixed_templates.due_day` (`1–31`, optional) is preserved as stored and never modified. Each occurrence's `due_date` is computed independently for its cycle: if `due_day` exceeds the target month's day count, it is clamped to that month's last day (e.g., `31` → Feb `28`/`29`). For the custom first cycle only, if the calculated `due_date` falls outside `[cycles.start_date, cycles.end_date]`, `fixed_occurrences.due_date` is set to `cycles.end_date`.
- Each payment against an occurrence inserts a `fixed_payment` row into `transactions` with `occurrence_id` referencing `fixed_occurrences.id` (and matching `cycle_id`, verified inside the repository transaction).
- Per-occurrence calculations and status synchronization (executed inside the same DB transaction whenever a `fixed_payment` is written or changed):
  - `paid = COALESCE(SUM(fixed_payment.amount), 0)` where `occurrence_id = occurrence.id`
  - `remaining = MAX(expected_amount - paid, 0)` (overpayment above `expected_amount` is allowed; full payment is recorded and `remaining` floors at `0`)
  - If `status != 'skipped'`:
    - `paid < expected_amount` (unpaid or partial payment): `status = 'pending'`
    - `paid >= expected_amount` (fully paid or overpaid, `remaining == 0`): `status = 'paid'`
  - Individual `fixed_payment` transactions can be edited or deleted while the cycle is active, atomically recalculating `paid`, `remaining`, and syncing `status` (`'pending'` ↔ `'paid'`) in the same DB transaction.
- **Skip & Un-Skip Behavior:**
  - **Skip:** Sets `fixed_occurrences.status = 'skipped'`. Any prior partial payments remain in `transactions` and keep their Wallet Balance impact; only the unpaid remainder leaves `Pending Obligations` (`BR-08`).
  - **Un-skip:** Allowed during an active cycle; recomputes `paid` vs. `expected_amount` and sets `status` to `'pending'` (`paid < expected_amount`) or `'paid'` (`paid >= expected_amount`).
- **Pending Obligations:**
  - `SUM(MAX(expected_amount - paid, 0))` computed **per occurrence** first, across all occurrences in the active cycle where `status = 'pending'`. (`'paid'` and `'skipped'` occurrences are excluded; never compute global `SUM(expected) - SUM(paid)` across multiple occurrences.)

---

## 5. Core Calculations (Derived, Never Stored)

For a given `cycle_id`:
- **Wallet Balance:**
  ```text
  WalletBalance =
      SUM(transactions.amount WHERE type IN ('opening_balance', 'income', 'carried_balance'))
    - SUM(transactions.amount WHERE type IN ('variable_expense', 'fixed_payment'))
  ```
- **Safe to Spend:**
  ```text
  SafeToSpend = WalletBalance - PendingObligations
  ```
- **Earned Income Total:**
  ```text
  EarnedIncome = SUM(transactions.amount WHERE type = 'income')
  ```
  (`opening_balance` and `carried_balance` are excluded.)

---

## 6. Relationships & Deletion Policies

All foreign keys use `ON DELETE RESTRICT` to protect financial history and prevent silent cascading data loss:

| Relationship | Cardinality | Foreign Key & Deletion Policy |
| --- | --- | --- |
| `cycles` → `transactions` | `1 — N` | `transactions.cycle_id → cycles.id` (`ON DELETE RESTRICT`) |
| `cycles` → `fixed_occurrences` | `1 — N` | `fixed_occurrences.cycle_id → cycles.id` (`ON DELETE RESTRICT`) |
| `categories` → `transactions` | `1 — N` | `transactions.category_id → categories.id` (`ON DELETE RESTRICT`) |
| `categories` → `fixed_templates` | `1 — N` | `fixed_templates.category_id → categories.id` (`ON DELETE RESTRICT`) |
| `categories` → `fixed_occurrences` | `1 — N` | `fixed_occurrences.category_id → categories.id` (`ON DELETE RESTRICT`) |
| `fixed_templates` → `fixed_occurrences` | `1 — N` | `fixed_occurrences.template_id → fixed_templates.id` (`ON DELETE RESTRICT`) |
| `fixed_occurrences` → `transactions` (`fixed_payment`) | `1 — N` | `transactions.occurrence_id → fixed_occurrences.id` (`ON DELETE RESTRICT`) |

- **Templates & Categories:** A fixed template can be permanently deleted only if it has never generated any `fixed_occurrences`. Once at least one occurrence exists, `ON DELETE RESTRICT` blocks deletion and the template can only be disabled (`is_active = 0`), preserving all historical occurrences and related `fixed_payment` transactions. Categories and income sources can be created, renamed, archived (`is_archived = 1`, hiding them from new transaction/template pickers while keeping historical records readable and allowing existing active templates referencing an archived category to continue generating occurrences), and permanently deleted only when never referenced (`ON DELETE RESTRICT` across `transactions`, `fixed_templates`, and `fixed_occurrences`). Default seeded categories/sources follow the same rules.
- **Closed Cycles (`BR-10`):** Closed cycles and all associated `fixed_occurrences` and `transactions` are read-only. Repository write/edit/delete methods must execute inside a DB transaction verifying `cycle.status = 'active'` (and `local_today <= cycle.end_date`).
- **First-Cycle Date Locking (`FR-01.2`):** Date editing applies only to the first cycle while `cycles.dates_locked = 0`. Inserting any first `transactions` row (including `opening_balance`) atomically sets `cycles.dates_locked = 1` in the same DB transaction, and deleting transactions never resets `dates_locked` to `0`. Subsequent cycles are always calendar-month aligned.

---

## 7. Cycle Transition & Skipped Months (Database Behavior)

Executed atomically inside a single Drift transaction on app launch/resume when comparing `local_today` (`'YYYY-MM-DD'`) against the current `cycles` state:
1. **Active cycle still valid (`local_today <= active_cycle.end_date`):** No cycle transition.
2. **Active cycle expired (`local_today > active_cycle.end_date`):**
   - Re-read active cycle inside the DB transaction (`status = 'active' AND closed_at IS NULL`) to guarantee single closing (`BR-16`).
   - Update expired cycle: `status = 'closed'`, `closed_at = now_utc_ms`, `updated_at = now_utc_ms`.
   - **Do not** create any `carried_balance` transaction (`BR-18`).
   - **Do not** create `cycles`, `fixed_occurrences`, or `transactions` rows for any skipped intermediate calendar months.
   - Determine whether `local_today` belongs to a calendar-aligned cycle following the first cycle:
     - If the first cycle ended early in the same calendar month (e.g., `Dec 15–Dec 20`) and `local_today` is still in that same month (`Dec 21–Dec 31`), **no active cycle is created** (`0` active rows in `cycles`) until the next calendar month starts (`Jan 1`).
     - Otherwise, create the active cycle for the current calendar month (`YYYY-MM-01` to last day of month, with Feb using `28` or `29` days) and generate `fixed_occurrences` for all `fixed_templates` where `is_active = 1`.
3. **No active cycle exists (`0` active rows) after first-cycle early end, and `local_today` reaches the next calendar month:**
   - Inside a single DB transaction, create the current calendar month's active cycle (`YYYY-MM-01` to month-end) and generate `fixed_occurrences` for active templates (skipping any fully missed intermediate months).

---

## 8. Indexes

- `cycles(status)` — **partial UNIQUE** (`WHERE status = 'active'`)
- `cycles(start_date)` — **UNIQUE**
- `categories(kind, name COLLATE NOCASE)` — **UNIQUE**
- `fixed_templates(is_active)` — speeds up active template lookup at cycle start
- `fixed_occurrences(template_id, cycle_id)` — **UNIQUE**
- `fixed_occurrences(cycle_id, status)` — speeds up Pending Obligations calculation
- `transactions(type)` — **partial UNIQUE** (`WHERE type = 'opening_balance'`)
- `transactions(cycle_id, type)` — speeds up Wallet Balance and Earned Income calculations
- `transactions(cycle_id, date)` — speeds up chronological `Transactions` list queries
- `transactions(occurrence_id)` — speeds up `fixed_payment` aggregation per occurrence

---

## 9. Migration Strategy
- Use Drift `schemaVersion` with explicit step-by-step migrations (`onUpgrade`); never use destructive database recreation in production.
- Execute `PRAGMA foreign_keys = ON` in `beforeOpen` (and verify foreign keys in migration tests).
- Ship every schema change with a Drift schema verification / migration test.
- Seed default income sources (`Salary`, `Freelance`, `Allowance`, `Gift`, `Other`) and default expense categories (`Food`, `Transportation`, `Shopping`, `Entertainment`, `Education`, `Health`, `Bills`, `Other`) in `onCreate` (`is_default = 1`, `is_archived = 0`).
- Store all money values as integer piastres from `v1` to prevent currency precision migrations.

---

## 10. Open Questions
All database and schema product decisions are finalized (`OPEN_DECISIONS.md`). Zero open schema questions remain.
