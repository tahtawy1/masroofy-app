# Masroofy — Database Design Review

**Reviewed Documents:**
- `docs/DATABASE_DESIGN.md` (Status: DRAFT)
- `docs/BUSINESS_RULES.md` (latest approved rules)
- `docs/PRD.md` (latest approved rules)
- `docs/FINANCIAL_LOGIC.md`
- `docs/DATA_FLOW.md`

> **Review Policy:** This document reviews `docs/DATABASE_DESIGN.md` against the latest approved business rules (`BUSINESS_RULES.md` and `PRD.md`) and SQLite/Drift best practices. Confirmed requirements are strictly separated from design recommendations. Unresolved product decisions are listed explicitly without inventing answers.

---

## 1. Current Design Summary

`docs/DATABASE_DESIGN.md` proposes a local-first SQLite schema managed via Drift using integer piastres (`1 EGP = 100 piastres`) and derived balances (no stored `wallet_balance` or `safe_to_spend` columns):

| Table | Purpose in Current Draft | Key Columns / Constraints |
| --- | --- | --- |
| `cycles` | Budget cycle periods | `id`, `start_date`, `end_date` (`<=`), `status` (`active` / `closed`), `closed_at`, `carried_forward_amount`, `next_cycle_id`; partial unique index on `status = 'active'`. |
| `categories` | Income sources and expense categories | `id`, `name`, `kind` (`income_source` / `expense`), `is_default`, `is_archived`; unique on `(kind, name)`. |
| `fixed_templates` | Recurring fixed expense definitions | `id`, `name`, `default_amount`, `category_id`, `due_day`, `is_active`. |
| `transactions` | Single table for inflows, variable expenses, fixed occurrences, and fixed payments | `id`, `cycle_id`, `type` (`opening_balance`, `income`, `carried_balance`, `variable_expense`, `fixed_occurrence`, `fixed_payment`), `amount`, `category_id`, `date`, `note`, `template_id`, `parent_id`, `status` (`pending` / `skipped`), `source_cycle_id`, `name_snapshot`, `due_date`, `created_at`, `updated_at`. |

**Suitability for SQLite and Drift (Overall Assessment):**
- **Strengths:** Using integer piastres, deriving `Wallet Balance` and `Safe to Spend` from records instead of storing mutable balances, snapshotting fixed template fields onto occurrences, using a partial unique index for a single active cycle, and requiring explicit Drift `onUpgrade` schema migrations are all well-suited for SQLite and Drift.
- **Gaps:** The current draft is **out of date** with the latest approved cycle and Carried Balance rules (it still models closing-time carry-forward and `source_cycle_id`), relies on **overloading `transactions`** with four distinct entity roles without SQLite type-level constraints, omits **`PRAGMA foreign_keys = ON`**, uses a **broken unique index** definition for `(template_id, cycle_id)`, and leaves **calendar-date vs. UTC-timestamp storage** unresolved—which directly risks `00:00` local expiration bugs.

*(Note: `docs/FINANCIAL_LOGIC.md` and `docs/DATA_FLOW.md` also contain references to the superseded manual/automatic carry-forward closing flow and will need alignment separately after schema decisions are finalized.)*

---

## 2. Missing Entities, Fields, or Relationships

### Confirmed Requirement Gaps (Schema Must Represent Approved Rules)
1. **Separate Table or Clean Separation for Fixed Expense Occurrences:**
   - **Confirmed Requirement:** `PRD.md` Section 8.1 notes *"The four-table design is the target, but correctness takes priority over an arbitrary tab[le count]."* `PRD.md` `FR-01.2` locks cycle dates upon the *"first transaction"*, while `FR-03.4` generates fixed obligations automatically at cycle start.
   - **Gap:** Putting `fixed_occurrence` (a non-cash obligation) inside `transactions` alongside actual financial movements conflates obligations with transactions and prevents clean `NOT NULL` / `CHECK` enforcement.
2. **Explicit `category_id` Semantics for `fixed_payment`:**
   - **Confirmed Requirement:** `PRD.md` `FR-05.4` requires an Expense Summary by category with percentages; `FR-03.8` records fixed expense payments.
   - **Gap:** `DATABASE_DESIGN.md` does not clarify whether `fixed_payment` rows store `category_id` directly or derive it through `parent_id → fixed_occurrence.category_id`.
3. **Audit Timestamps on `fixed_templates` (and `cycles`):**
   - **Gap:** `transactions` includes `created_at / updated_at`, whereas `fixed_templates`, `categories`, and `cycles` lack creation/update timestamps (helpful for deterministic ordering and debugging cycle transitions).

### Recommended Additions (Not Required by PRD, Recommended for Correctness)
- **Dedicated `fixed_occurrences` Table (or `fixed_occurrences` + `fixed_payments`):** Separating non-monetary obligations (`fixed_occurrences`) from cash-affecting `transactions` eliminates most nullable-column and self-FK weaknesses (see Section 3).
- **`ON DELETE` Foreign Key Policies:** Every foreign key in `DATABASE_DESIGN.md` omits `ON DELETE` behavior (`RESTRICT`, `CASCADE`, or `SET NULL`).
- **Cycle Type / Alignment Distinction (Optional):** An optional flag or convention distinguishing the custom-range first cycle from calendar-month-aligned subsequent cycles (`YYYY-MM-01` to month-end) makes validation and skipped-month detection explicit.

---

## 3. Critical Design Problems

### P-01 — Obsolete Automatic / Closing-Time Carry-Forward Fields Contradict Approved Rules
- **Location:** `cycles.carried_forward_amount`, `cycles.next_cycle_id`, `transactions.source_cycle_id`, `DATABASE_DESIGN.md` Open Questions #4 and #5.
- **Confirmed Requirement:** `BUSINESS_RULES.md` and `PRD.md` (`FR-01.4`, `FR-01.5`, `FR-02.5`, `BR-18`) state:
  - *Never automatically carry forward the previous cycle's balance.*
  - *No manual cycle-closing confirmation is required.*
  - *Carry-forward is a separate incoming transaction in the current cycle; the user may manually add an amount and classify it as Carried Balance.*
  - *Skipped months generate no cycle records, transactions, or obligations.*
- **Problem:** `cycles.carried_forward_amount` models the removed closing-time balance transfer, and `transactions.source_cycle_id` assumes Carried Balance references a specific closed cycle (which `PRD.md` `FR-02.5` removed, and which breaks when intermediate months are Skipped). Additionally, `cycles.next_cycle_id` creates an unnecessary self-referencing 1—1 link that can skip months (e.g., Jan → Apr) and requires a two-step write on transition.
- **Impact:** Retaining these fields encourages obsolete closing-time carry-forward logic and contradicts `BR-18`.

### P-02 — `transactions` Table Overloading Prevents Schema-Level Integrity
- **Location:** `transactions` table and `Transaction Types`.
- **Problem:** Combining `opening_balance`, `income`, `carried_balance`, `variable_expense`, `fixed_occurrence`, and `fixed_payment` into one table forces almost every domain column (`category_id`, `template_id`, `parent_id`, `status`, `name_snapshot`, `due_date`) to be `NULL`able:
  - Nothing prevents an `income` or `variable_expense` row from having `category_id = NULL`, `status = 'skipped'`, or `parent_id != NULL`.
  - Nothing prevents a `fixed_payment` from referencing an `income` row or a `fixed_occurrence` from a **different cycle** via `parent_id`.
  - `fixed_occurrence` rows live in `transactions`, so any check for *"first transaction recorded"* (`FR-01.2`) or wallet balance summation must remember to filter out `type = 'fixed_occurrence'`.
- **Impact:** High risk of silent data corruption, orphaned/mismatched `parent_id` references, and accidental inclusion of unpaid obligations in Wallet Balance or cycle-date locking checks.

### P-03 — Unique Index `transactions(template_id, cycle_id)` Is Unsafe Unless Partial
- **Location:** `DATABASE_DESIGN.md` Indexes (line 101): `transactions(template_id, cycle_id) — UNIQUE for occurrences`.
- **Problem:**
  1. In standard SQLite/Drift, declaring a regular `UNIQUE(template_id, cycle_id)` constraint is table-wide, not filtered by `type = 'fixed_occurrence'`. While SQLite treats `NULL`s as distinct, any future row with `template_id` set (e.g., a payment carrying `template_id` for reporting) would violate the unique index.
  2. Drift's standard column/table annotations do not express partial `WHERE` indexes directly without explicit `Index` / SQL `CREATE UNIQUE INDEX ... WHERE type = 'fixed_occurrence'`.
- **Impact:** Either duplicate occurrences can be generated if the index is omitted in Drift, or valid payment rows fail if `template_id` is ever populated outside occurrences.

### P-04 — Unresolved Date Storage Format Risks `00:00` Expiration & Calendar Alignment Bugs
- **Location:** `DATABASE_DESIGN.md` Conventions (line 9) and `cycles` / `transactions` `DATE` / `DATETIME` columns.
- **Problem:** The draft leaves `"INTEGER (epoch milliseconds, UTC) or ISO TEXT"` undecided while mixing abstract `DATE` and `DATETIME` column types. Under the approved rules:
  - Cycles align to **local calendar dates** (`Dec 15–Dec 20`, `Jan 1–Jan 31`, `Feb 1–Feb 28/29`) and expire at **`00:00` local time** on the day after the inclusive `end_date`.
  - `RemainingDays` (`PRD.md` `FR-06.3`) counts local calendar days including today.
  - Storing pure calendar dates (`start_date`, `end_date`, transaction `date`, `due_date`) as UTC epoch milliseconds causes timezone/DST off-by-one errors (e.g., `00:30` local time in `UTC+2` falls on the previous UTC calendar day).
- **Impact:** Incorrect cycle expiration timing, wrong skipped-month detection, and off-by-one `RemainingDays` / `DailyAverage` values.

### P-05 — Missing Calendar-Cycle & Overlap Constraints on `cycles`
- **Location:** `cycles` table.
- **Confirmed Requirement:** Only one active cycle at a time (`BR-02`), subsequent cycles strictly align to calendar months (`1st` to last day of month), and skipped months must **not** get cycle rows.
- **Problem:** Beyond `status = 'active'` partial uniqueness and `start_date <= end_date`, nothing prevents:
  - Creating two closed cycles for the same month or overlapping date ranges.
  - Storing `status = 'closed'` with `closed_at IS NULL`, or `status = 'active'` with `closed_at IS NOT NULL`.
  - Leaving `cycles` with `0` active rows during an unexpected failure, or accidentally inserting skipped-month rows.

### P-06 — Fixed Expense Partial Payment Status Representation Conflicts with PRD (`Paid` vs. `Pending`)
- **Location:** `transactions.status` (`pending` / `skipped`) and `DATABASE_DESIGN.md` line 82.
- **Problem:** `DATABASE_DESIGN.md` proposes displaying `Paid` whenever `paid > 0`, even when `remaining > 0`, whereas `PRD.md` `FR-03.6` and `BUSINESS_RULES.md` state *"Remaining unpaid amount stays Pending"* and *"Include the remaining 300 EGP in Pending Obligations."* The column `status` only stores `'pending'` or `'skipped'` and never `'paid'`, leaving partial-payment display vs. filtering ambiguous.

---

## 4. Data Integrity Risks

1. **SQLite Foreign Keys Disabled by Default in Drift:**
   - SQLite ignores all `FOREIGN KEY` constraints unless `PRAGMA foreign_keys = ON` is executed in Drift's `MigrationStrategy.beforeOpen`. `DATABASE_DESIGN.md` does not specify this, risking dangling `cycle_id`, `category_id`, `template_id`, and `parent_id` references.
2. **Closed-Cycle Immutability Relies Solely on Application Code:**
   - `BUSINESS_RULES.md` requires closed cycles and their transactions to be strictly read-only (`BR-10`). `DATABASE_DESIGN.md` has no database-level safeguard (or documented repository transaction guard) preventing mutations on rows whose `cycle_id` belongs to a `closed` cycle.
3. **Case-Sensitive Category Uniqueness (`categories(kind, name)`):**
   - SQLite `TEXT` `UNIQUE(kind, name)` is case-sensitive (`'Food'` vs `'food'`). Users could accidentally create duplicate categories/sources unless `COLLATE NOCASE` or normalized uniqueness is enforced.
4. **Cross-Cycle `parent_id` Mismatch on `fixed_payment`:**
   - Because `fixed_payment` has both `cycle_id` and `parent_id → transactions.id`, a bug could link a payment in Cycle B to a `fixed_occurrence` in Cycle A unless `fixed_payment` either omits redundant `cycle_id` (not ideal for fast cycle queries) or enforces same-cycle integrity in the repository / separate table design.
5. **Overpayment Aggregation Pitfall in `Pending Obligations`:**
   - As `DATABASE_DESIGN.md` notes (`SUM(MAX(amount - paid, 0))`), if overpayment on one occurrence is possible, `Pending Obligations` **must** compute `MAX(expected - paid, 0)` per occurrence before summing across occurrences—never `SUM(expected) - SUM(paid)` globally, which would erroneously cancel out other unpaid bills.
6. **Multiple `opening_balance` Rows Risk:**
   - `PRD.md` `FR-02.4` defines Opening Balance as a one-time initial setup entry. No constraint prevents inserting multiple `opening_balance` rows in the first cycle or in subsequent cycles.
7. **Deleting Templates or Archiving Categories Referenced by Occurrences/Templates:**
   - `fixed_templates` references `categories.id`, and `fixed_occurrence` references `fixed_templates.id`. Without explicit `ON DELETE RESTRICT` (and disable/archive-only semantics), deleting a category or template could either fail with an FK error or break historical snapshots.
8. **Missing `CHECK` Constraints on Monetary Amounts & Enums:**
   - `amount > 0` (for `income`, `variable_expense`, `fixed_payment`), `default_amount` positivity, `due_day BETWEEN 1 AND 31`, and `status`/`type`/`kind` enum checks are not enforced at the SQLite table level.

---

## 5. Recommended Changes

*(All items below are **recommendations** for updating `docs/DATABASE_DESIGN.md` once unresolved product questions in Section 6 are answered; no code or existing docs have been changed.)*

### A. Align Schema with Latest Approved Cycle & Carried Balance Rules (Required by Approved Rules)
1. **Remove `cycles.carried_forward_amount`:** No balance is carried forward at cycle closing.
2. **Remove `transactions.source_cycle_id` (unless product explicitly wants optional manual reference):** Carried Balance is a separate manual incoming transaction in the current cycle (`FR-02.5`).
3. **Evaluate removing `cycles.next_cycle_id`:** Cycles can be ordered unambiguously by `start_date` without maintaining a nullable self-FK across skipped months.
4. **Close out `DATABASE_DESIGN.md` Open Questions #4 and #5:** Automatic closing never carries forward balances and never creates cycle records for skipped months.

### B. Separate Fixed Occurrences from Financial Transactions (Strongly Recommended)
- Replace the overloaded `transactions` single-table approach with **5 clean tables** (permitted by `PRD.md` §8.1: *"correctness takes priority over an arbitrary tab[le count]"*):
  1. `cycles`
  2. `categories`
  3. `fixed_templates`
  4. `fixed_occurrences` (`id`, `cycle_id` NOT NULL, `template_id` NOT NULL, `category_id` NOT NULL, `name_snapshot` NOT NULL, `expected_amount` NOT NULL, `due_date` NULL, `status` NOT NULL `pending`/`skipped`, `created_at`, `updated_at`; `UNIQUE(template_id, cycle_id)`)
  5. `transactions` (`id`, `cycle_id` NOT NULL, `type` IN `('opening_balance', 'income', 'carried_balance', 'variable_expense', 'fixed_payment')`, `amount` NOT NULL, `category_id`, `occurrence_id` NULL → `fixed_occurrences.id`, `date` NOT NULL, `note` NULL, `created_at`, `updated_at`)
- **Benefits:** Clean `NOT NULL` and `CHECK` constraints per table, trivial `UNIQUE(template_id, cycle_id)` without partial-index workarounds, no `fixed_occurrence` pollution in `Transactions` lists or `FR-01.2` date-locking queries, and clean `1—N` relationship from `fixed_occurrences` to `fixed_payment` transactions.

*(Alternative if strictly keeping 4 tables:)* Keep `transactions`, but enforce **partial unique index** `UNIQUE(template_id, cycle_id) WHERE type = 'fixed_occurrence'`, add SQLite `CHECK` constraints verifying required non-null fields per `type`, and exclude `type = 'fixed_occurrence'` explicitly in wallet/list/first-transaction queries.

### C. Standardize Date Storage & Enforce SQLite Integrity in Drift
1. **Separate Calendar Dates from UTC Timestamps:**
   - Store pure calendar dates (`cycles.start_date`, `cycles.end_date`, `transactions.date`, `fixed_occurrences.due_date`) as ISO-8601 date-only `TEXT` (`'YYYY-MM-DD'`) or `YYYYMMDD` `INTEGER` so local-calendar comparisons (`00:00` next-day expiration, month boundaries, `RemainingDays`) are completely immune to UTC/DST shifts.
   - Store audit instants (`closed_at`, `created_at`, `updated_at`) as UTC epoch `INTEGER` (Drift default) or ISO-8601 UTC `TEXT`.
2. **Enable Foreign Keys in Drift `beforeOpen`:** Explicitly document `PRAGMA foreign_keys = ON` in `DATABASE_DESIGN.md` Migration Strategy / Drift configuration.
3. **Add `CHECK` & Case-Insensitive Constraints:**
   - `categories`: `UNIQUE(kind, name COLLATE NOCASE)` (or normalized lowercase lookup column).
   - `cycles`: `CHECK(start_date <= end_date)`, `CHECK((status = 'active' AND closed_at IS NULL) OR (status = 'closed' AND closed_at IS NOT NULL))`, and repository/migration guard preventing overlapping cycle dates.
   - `transactions`: `CHECK(amount > 0)` (or `>= 0` if `opening_balance = 0` is stored).
4. **Standardize PK & `ON DELETE` Rules:** Use consistent `INTEGER PK` across all tables (Drift `autoIncrement()`), disable/archive rather than hard-delete categories and templates (`ON DELETE RESTRICT`), and define `ON DELETE RESTRICT` (or `CASCADE` if occurrence deletion is ever allowed) for `parent_id`/`occurrence_id`.
5. **Enforce Atomic Cycle Transition & Skipped-Month Check on App Open/Resume:** Inside a single Drift `transaction`:
   - Re-read the active cycle (`status = 'active' AND closed_at IS NULL`).
   - If expired (`local_today > active_cycle.end_date`), close it (`status = 'closed'`, `closed_at = now`).
   - Compute the current calendar month's boundaries (`YYYY-MM-01` to month-end) directly from `local_today`—without inserting any rows for intermediate skipped months—insert the new active cycle, and generate `fixed_occurrences` for active `fixed_templates`.

---

## 6. Unresolved Questions Requiring Product Decisions

The following product decisions remain unresolved and affect final schema constraints and queries:

1. **Mid-Month Gap After a Custom First Cycle End Date:**
   - If the first cycle has a custom end date before month-end (e.g., `Dec 15–Dec 20`) and the user opens the app on `Dec 25`, what happens between `Dec 21` and `Dec 31` before `January 1–January 31` begins? (Does the user remain without an active cycle until Jan 1, or does another rule apply?)
2. **`FR-01.2` Date Editing vs. Calendar-Aligned Subsequent Cycles:**
   - Does `"Start and end dates are editable before first transaction"` (`FR-01.2`) apply **only to the first cycle**, given that all subsequent cycles must strictly align with full calendar months? And which records count as the *"first transaction"* that locks dates (e.g., does `Opening Balance` or `Carried Balance` lock first-cycle dates)?
3. **Manual `Carried Balance` Rules (`FR-02.5`):**
   - Must a manual `Carried Balance` transaction have `amount > 0`?
   - Can it be edited or deleted while the cycle is active?
   - Can multiple `Carried Balance` transactions exist in one cycle, and is `source_cycle_id` completely dropped?
4. **Partial Payment Status, Overpayment, Payment Edit/Delete, and Skip Rules:**
   - When `0 < paid < expected`, is the displayed status `Pending`, `Paid`, or `Partially Paid`?
   - Is overpayment (`paid > expected`) allowed?
   - Can individual `fixed_payment` records be edited or deleted independently (reopening `RemainingAmount`)?
   - If an obligation is skipped after a partial payment, do prior payments stay deducted from Wallet Balance? Can a skipped obligation be un-skipped in the same cycle?
5. **Fixed Template `Due Date` & `Default Amount` Validation:**
   - Is template due date a day-of-month (`1–31`) with clamping for short months (e.g., `31` → `28`/`29` in Feb), and must `default_amount` be `> 0`?
   - Does creating or enabling a template mid-cycle generate an occurrence for the current active cycle or only future cycles?
   - Can templates be deleted, or only disabled (`is_active = false`)?
6. **`Opening Balance` Storage (`0` EGP & Mutability):**
   - If the user enters `0 EGP` during onboarding, should an `opening_balance` row with `amount = 0` be stored or omitted? Can `Opening Balance` be edited later while the first cycle is active?
7. **`fixed_payment` Category Attribution (`FR-05.4`):**
   - Does the Dashboard Expense Summary include `fixed_payment`s alongside `variable_expense`s? (If so, storing or joining `category_id` consistently must be finalized.)
8. **Negative `WalletBalance` Handling:**
   - Can `WalletBalance` go below `0`, or must expenses be blocked if `WalletBalance` would become negative (despite `SafeToSpend` never blocking spending)?
9. **Category Management Rules:**
   - Confirm whether categories/sources can be renamed, archived (`is_archived`), or deleted, and confirm case-insensitive uniqueness (`COLLATE NOCASE`).
10. **Truncated PRD Section 8:**
    - Complete the truncated text at the end of `PRD.md` Section 8.1 to confirm any remaining database requirements.
