# Masroofy — PRD, Business Rules & MVP Scope Review

**Reviewed Documents:**
- `docs/PRD.md` (Version 1.0, December 2026)
- `docs/BUSINESS_RULES.md`
- `docs/MVP_SCOPE.md`

**Severity Definitions:**
- **Critical:** Must be resolved before database and core logic implementation.
- **Important:** Must be resolved before implementing the related feature.
- **Deferred:** Can be postponed beyond MVP.

---

## Executive Summary

| Classification | Count | Key Themes |
| --- | --- | --- |
| **Critical** | 10 | Partial-payment status conflict, cycle expiration boundary, manual vs. automatic closing trigger, negative Wallet Balance vs. carry-forward bounds, `DailyAverage` edge cases, truncated PRD Section 8, fixed template `Due Date` & lifecycle rules, cycle date locking rules, transaction date bounds, new cycle date assignment. |
| **Important** | 11 | `BUSINESS_RULES.md` vs. `PRD.md` minor mismatches (`BR-14` active guard, `"No grace period"`), Expense Summary scope, monetary input precision & percentage rounding, default categories/sources & category lifecycle, Historical Cycles & Transactions UI details, Fixed template deletion / cycle date edit UI, `FR-05.4` chart complexity vs. `MVP_SCOPE.md`, missing Section 7 user scenarios. |
| **Deferred** | 2 | Optional minimum daily spending preference & `settings` screen (`FR-06.3`), interactive category chart drill-down if simplified for v1 (`FR-05.4`). |

---

## 1. Contradictions Between the Documents

### C-01 — `[Critical]` Partial Payment Status Definition Conflicts Between `Paid` and `Pending`
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-03.5 — Fixed Expense Statuses`, `FR-03.6 — Partial Payments`); `BUSINESS_RULES.md` (`Fixed Expenses`).
- **Problem:** `FR-03.5` defines only three statuses (`Paid`, `Pending`, `Skip`) where `Paid` means *"Some or all of the amount has been paid"* and `Pending` means *"The remaining amount is still unpaid"*. In `FR-03.6` (expected 1,000 EGP, paid 700 EGP), the requirement says *"Keep 300 EGP as Pending. Include the remaining 300 EGP in Pending Obligations."* `BUSINESS_RULES.md` similarly lists only `Paid, Pending, Skip` and states *"Remaining unpaid amount stays Pending."* A partially paid obligation satisfies both `Paid` ("some... paid") and `Pending` ("remaining... unpaid") simultaneously.
- **Why It Matters:** Database modeling, status filtering, and dashboard Pending Obligations display depend on an unambiguous single status state (or explicit separation between display status and remaining balance).
- **Exact Clarification Needed:** When `0 < paid < expected`, should the obligation's status be `Pending`, `Paid`, or a fourth status (e.g., `Partially Paid`), and should it remain visible in the Pending Fixed Expenses list on the Dashboard?

### C-02 — `[Critical]` Cycle Expiration Boundary Conflicts with 1-Day Cycles and `RemainingDays`
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-01.2 — Cycle Date Rules`, `FR-01.3 — Active Cycle`, `FR-01.4 — Cycle Expiration`, `FR-06.3 — Daily Spending Indicator`); `BUSINESS_RULES.md` (`Budget Cycles`).
- **Problem:** `FR-01.2` allows `start_date <= end_date` (permitting a 1-day cycle where `start_date == end_date`), and `FR-06.3` defines `RemainingDays` as *"number of calendar days remaining in the current cycle, including today."* However, `FR-01.3` states *"A cycle remains active until its end date,"* `FR-01.4` states *"When the end date is reached: The application prevents new transactions from being added to the expired cycle,"* and `BUSINESS_RULES.md` states *"No grace period."* If `end_date` is already expired (`today >= end_date`), a 1-day cycle expires immediately on day 1 and `RemainingDays` can never equal `1` on `end_date`.
- **Why It Matters:** Cycle expiration checks, transaction write guards, and `DailyAverage` depend on whether `end_date` is inclusive (expires on `today > end_date`) or exclusive (expires on `today >= end_date`).
- **Exact Clarification Needed:** Is `end_date` the final active day of the cycle (so expiration triggers when `today > end_date`), or does the cycle expire as soon as `today >= end_date`?

### C-03 — `[Critical]` Manual Cycle Closing (`FR-01.4`) vs. Automatic Cycle Closing (`FR-01.6`) Trigger Conflict
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-01.4 — Cycle Expiration`, `FR-01.6 — Automatic Closing`) & Section 7 (Scenarios G & H); `BUSINESS_RULES.md` (`Budget Cycles`).
- **Problem:** `FR-01.4` states that when the end date is reached, the app displays the Cycle Closing screen so the user can review the summary and choose a carry-forward amount. `FR-01.6` states that if the user does not close the cycle manually, the app must automatically complete the closing process with full remaining wallet balance *"when the user next opens it after expiration."* Because Masroofy is a local-first mobile app with no background closing rule defined and `BUSINESS_RULES.md` mandates `"No grace period"`, both flows occur when the user opens the app after expiration, with no rule defining when manual closing (`FR-01.4`) vs. automatic closing (`FR-01.6`) applies.
- **Why It Matters:** The app cannot determine on launch after expiration whether to prompt the user with the manual Cycle Closing screen or silently close the cycle with full carry-forward.
- **Exact Clarification Needed:** Under what exact condition is the manual Cycle Closing screen (`FR-01.4`) shown instead of performing Automatic Closing (`FR-01.6`)? (For example: is manual closing shown on the first open after expiration, or only triggered manually before/on `end_date`, while automatic closing triggers only after `end_date`?)

### C-04 — `[Critical]` Negative `WalletBalance` Possibility Conflicts with Carry-Forward Bounds and No-Debt Rule
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-01.5 — Cycle Closing`, `FR-04.1 — Wallet Calculation`, `FR-06.2 — Behavior`) & Section 6 (`BR-11`, `BR-12`); `BUSINESS_RULES.md` (`Wallet`, `Safe to Spend`, `Budget Cycles`).
- **Problem:** `FR-06.2` / `BR-12` state that `SafeToSpend` never blocks spending and negative values are allowed. Because `WalletBalance = OpeningBalance + Income + CarriedBalance - PaidExpenses` (`FR-04.1`), unblocked spending can cause `PaidExpenses` to exceed inflows, making `WalletBalance < 0`. However, `FR-01.5` and `BUSINESS_RULES.md` require `CarryForwardAmount` to be *"between zero and the current wallet balance"* (`[0, WalletBalance]`), which has no valid value if `WalletBalance < 0`, and `FR-01.6` (carrying forward full `WalletBalance`) would carry a negative balance into the next cycle—conflicting with `BR-11` (`No debt tracking`).
- **Why It Matters:** Core wallet arithmetic, expense write validation, and cycle-closing carry-forward validation cannot be implemented without knowing whether `WalletBalance` can be negative.
- **Exact Clarification Needed:** Can `WalletBalance` become negative (or are expenses exceeding `WalletBalance` blocked/prevented)? If `WalletBalance < 0` is allowed, what is the carry-forward behavior for both manual and automatic cycle closing?

### C-05 — `[Important]` `PRD.md` Non-Goals and Navigation vs. `MVP_SCOPE.md` Exclusions
- **Affected Document & Section:** `PRD.md` Section 1.4 (`Non-Goals`), Section 4 (`Application Structure & Navigation`), Section 5 (`FR-01.7`, `FR-05.4`, `FR-05.5`, `FR-06.3`); `MVP_SCOPE.md` (`Main Navigation`, `Excluded`).
- **Problem:**
  1. `MVP_SCOPE.md` excludes `Spending Insights as a separate feature` and `Advanced Reports`, whereas `PRD.md` Section 1.4 excludes `AI financial recommendations` and `Advanced financial analytics` (different terms, slightly different boundaries). Meanwhile, `PRD.md` `FR-05.4` requires an interactive category expense chart with percentages and transaction drill-down inside Home Dashboard.
  2. `PRD.md` Section 4 adds `settings` as a supporting screen and `FR-01.7` requires viewing historical cycle summaries, neither of which is reflected in `MVP_SCOPE.md`.
- **Why It Matters:** Without aligning these boundaries, UI scope can drift into building standalone reporting/analytics or settings screens excluded by `MVP_SCOPE.md`.
- **Exact Clarification Needed:** Confirm that `FR-05.4` and `FR-05.5` are strictly in-Dashboard summaries (not standalone insights/reports), confirm whether Historical Cycles viewing is in MVP and where it lives in navigation, and confirm whether `settings` is in MVP or deferred.

---

## 2. Missing or Ambiguous Requirements

### M-01 — `[Critical]` PRD Section 8 (`Data & Database Requirements`) Is Incomplete / Truncated
- **Affected Document & Section:** `PRD.md` Section 8 (`Data & Database Requirements`, lines 387–389).
- **Problem:** `PRD.md` cuts off mid-sentence: `"The four-table design is the target, but correctness takes priority over an arbitrary tabl"` with an explicit note that the source text was cut off.
- **Why It Matters:** Any missing database, migration, or non-functional data requirements from the remainder of Section 8 are absent from the approved specification.
- **Exact Clarification Needed:** Provide the complete remaining text of `PRD.md` Section 8 (and confirm schema rules).

### M-02 — `[Critical]` `DailyAverage` Behavior on Cycle End, Negative Values, and Rounding (`FR-06.3`)
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-06.3 — Daily Spending Indicator`).
- **Problem:** `FR-06.3` explicitly states: *"The exact display behavior when the cycle ends or the value is negative must be handled explicitly."* It also does not specify rounding/truncation when dividing integer piastres by `RemainingDays` or the timezone/calendar-day rule for computing `RemainingDays`.
- **Why It Matters:** Division by zero (`RemainingDays <= 0`), negative daily averages, and rounding discrepancies directly affect core financial logic and unit tests.
- **Exact Clarification Needed:**
  1. What should `DailyAverage` return/display when `RemainingDays <= 0`?
  2. What should `DailyAverage` return/display when `SafeToSpend < 0`?
  3. Should `DailyAverage` use floor, truncate, or half-up rounding, and to what precision (whole EGP vs. piastres)?
  4. Should `RemainingDays` always use the device's local calendar date?

### M-03 — `[Critical]` Fixed Expense Template `Due Date`, Mid-Cycle Activation, Overpayment, and Un-skip Rules
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-03.3`–`FR-03.9`); `BUSINESS_RULES.md` (`Fixed Expenses`).
- **Problem:** Multiple core rules for Fixed Expenses are unspecified:
  1. `FR-03.3` specifies `Default Amount: Required` without stating `> 0`, and lists `Due Date: Optional` without defining whether it is a day-of-month (`1–31`, plus short-month handling like Feb 28/29) or a specific calendar date.
  2. `FR-03.4` states active templates generate obligations for every new cycle, leaving unspecified whether creating or re-enabling a template *mid-cycle* generates an obligation in the active cycle.
  3. `FR-03.6` / `FR-03.8` do not state whether overpayment (`paid > expected`) is allowed, or whether individual partial payments can be edited/deleted independently.
  4. `FR-03.7` does not state whether a `Skipped` obligation can be un-skipped or paid later in the same cycle, or what happens if an obligation is skipped *after* a partial payment was already made.
  5. `FR-03.9` states *"The user can modify the next cycle's expected amount if necessary"* without clarifying whether users can override a single active cycle's occurrence amount without modifying the template.
- **Why It Matters:** These rules determine the `fixed_templates` and `transactions` schema (whether occurrences and payments are separate rows, `due_day` vs `due_date`, constraints) and core fixed-expense logic.
- **Exact Clarification Needed:** Specify: (a) `Default Amount` validation (`> 0`?); (b) `Due Date` representation and short-month behavior; (c) mid-cycle template creation/activation behavior; (d) overpayment and payment edit/delete rules; (e) skip-after-partial-payment and un-skip rules; (f) whether single-cycle occurrence amounts are editable.

### M-04 — `[Critical]` Cycle Date Immutability Trigger & Opening/Carried Balance Mutability
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-01.2 — Cycle Date Rules`, `FR-02.4 — Opening Balance`, `FR-02.5 — Carried Balance`, `FR-02.6 — Editing and Deleting`); `BUSINESS_RULES.md` (`Budget Cycles`, `Transactions`).
- **Problem:** `FR-01.2` locks cycle `start_date` and `end_date` *"once the first transaction is recorded."* It is unclear whether:
  1. `Opening Balance` (including `0` EGP) or auto-generated fixed expense occurrences count as the "first transaction" that locks dates (if `Opening Balance` locks dates during onboarding, `FR-01.2` date editing before first transaction would almost never be usable).
  2. `Opening Balance` and `Carried Balance` can be edited or deleted while the cycle is active (`FR-02.6` only mentions income transactions, while `BUSINESS_RULES.md` says *"Transactions can be edited or deleted while their cycle is active"*).
- **Why It Matters:** Database write guards and onboarding/cycle-settings behavior depend on what locks cycle dates and which special balance records are mutable.
- **Exact Clarification Needed:** Confirm which record types lock cycle dates under `FR-01.2` (only user-added earned income / variable expenses / fixed payments, or also `Opening Balance` / `Carried Balance` / occurrences?), and clarify whether `Opening Balance` and `Carried Balance` are editable/deletable during an active cycle.

### M-05 — `[Critical]` Transaction Date Validation Bounds
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-01.3`, `FR-02.2`, `FR-03.1`, `FR-03.8`); `BUSINESS_RULES.md` (`General`, `Transactions`).
- **Problem:** Every transaction belongs to one cycle (`BR-03`) and defaults its date to today, but neither `PRD.md` nor `BUSINESS_RULES.md` specifies whether a user-selected transaction date must fall within the active cycle's `[start_date, end_date]`, whether backdating into a closed cycle's date range is allowed, or whether future dates are allowed.
- **Why It Matters:** Core transaction validation and date-sorted transaction queries/summaries depend on whether transaction dates are bounded by the active cycle's dates.
- **Exact Clarification Needed:** Must a transaction's date fall within `[active_cycle.start_date, active_cycle.end_date]` and `<= today`, or can users enter any date while the transaction remains scoped to the active cycle?

### M-06 — `[Critical]` New Cycle Date Calculation on Manual & Automatic Closing
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-01.4 — Cycle Expiration`, `FR-01.6 — Automatic Closing`); `BUSINESS_RULES.md` (`Budget Cycles`).
- **Problem:** `FR-01.1` defines date selection for the *first* cycle only. Neither `PRD.md` nor `BUSINESS_RULES.md` specifies how the *next* cycle's `start_date` and `end_date` are determined during manual closing (`FR-01.4`) or automatic closing (`FR-01.6`), nor what happens during automatic closing if multiple cycle periods have elapsed while the app was closed.
- **Why It Matters:** Cycle closing cannot create the next cycle without deterministic `start_date` / `end_date` rules and multi-cycle gap behavior.
- **Exact Clarification Needed:**
  1. During manual closing, does the user pick/confirm the new cycle's `start_date` and `end_date`, or are they auto-computed (e.g., `previous_end_date + 1` to `+1 calendar month`)?
  2. During automatic closing, what `start_date` and `end_date` are assigned to the new cycle, and if multiple cycles elapsed while unopened, does the app close once or chain-close intermediate cycles?

### M-07 — `[Important]` Expense Summary Scope & Chart Empty/Rounding Rules (`FR-05.4`)
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-05.4 — Expense Summary`).
- **Problem:** `FR-05.4` requires displaying expense totals by category with percentages, an interactive chart, and category drill-down. It does not specify whether `Expense Summary` includes only `Variable Expenses` or both `Variable Expenses` and `Fixed Expense Payments` (both have categories and contribute to `Paid Expenses`), how percentages are rounded, or what is displayed when total expenses equal `0`.
- **Why It Matters:** Directly determines the Dashboard Expense Summary query and chart calculation logic.
- **Exact Clarification Needed:** Confirm whether `FR-05.4` aggregates `variable_expense` only or `variable_expense + fixed_payment`, specify percentage rounding precision, and define the zero-expense state.

### M-08 — `[Important]` Monetary Input Precision (Whole EGP vs. Piastres)
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-02.2`, `FR-03.1`, `FR-03.3`, `FR-03.6`, `FR-01.5`) & Section 6 (`BR-01`); `BUSINESS_RULES.md` (`General`).
- **Problem:** Currency is EGP only (`BR-01`), and all PRD examples use whole EGP (`5,000 EGP`, `1,000 EGP`, `700 EGP`). Neither `PRD.md` nor `BUSINESS_RULES.md` specifies whether users can enter decimal/piastre amounts (e.g., `25.50 EGP`) or only whole integers, nor how fractional piastres are formatted in UI.
- **Why It Matters:** Affects numeric keyboard/input validation and display formatting across all forms and Dashboard cards.
- **Exact Clarification Needed:** Confirm whether user input and display allow two-decimal EGP (piastres) or whole EGP only.

### M-09 — `[Important]` Default Seeded Categories/Sources & Category Management Rules
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-02.1 — Income Sources`, `FR-03.2 — Expense Categories`).
- **Problem:** `FR-02.1` and `FR-03.2` list *"Examples"* (`Salary, Freelance, Allowance, Gift, Other` and `Food, Transportation, Shopping, Entertainment, Education, Health, Bills, Other`), and `FR-03.2` states default categories are provided. It is not specified: (a) the exact final list of seeded expense categories and whether default income sources are also seeded, (b) whether category/source names are case-insensitively unique, and (c) whether users can edit, delete, or archive categories/sources (and how historical or active transactions behave if modified).
- **Why It Matters:** Needed before implementing database `onCreate` seeding and Income/Expense category pickers.
- **Exact Clarification Needed:** Confirm the exact default income sources and expense categories to seed, uniqueness rules, and whether categories/sources can be renamed, archived, or deleted.

### M-10 — `[Important]` Historical Cycles Navigation & Transactions List Behavior
- **Affected Document & Section:** `PRD.md` Section 4 (`Application Structure & Navigation`), Section 5 (`FR-01.7 — Historical Cycles`, `FR-05.6 — Navigation`).
- **Problem:** `FR-01.7` requires users to view previous cycle summaries, and Section 4 defines `Transactions` as a chronological list with details, edit, and delete actions. Unspecified:
  1. Where Historical Cycles are accessed in the UI (not listed in Section 4's main destinations or supporting screens) and whether historical transactions/fixed expenses can be viewed in read-only detail or only cycle totals.
  2. Whether the `Transactions` tab defaults to the active cycle only, how `Fixed Expense Payments` vs. `Variable Expenses` vs. `Opening/Carried Balance` appear in the chronological list, and whether search/filtering is part of MVP.
- **Why It Matters:** Required to design navigation routes (`go_router`) and the Transactions / Historical Cycles screens without guessing.
- **Exact Clarification Needed:** Specify navigation entry point and content scope for Historical Cycles (`FR-01.7`), and clarify which transaction types appear in the `Transactions` tab (and whether filtering is included).

### M-11 — `[Important]` Fixed Template Deletion & Pre-First-Transaction Cycle Date Editing UI
- **Affected Document & Section:** `PRD.md` Section 4 (`Fixed Expenses`), Section 5 (`FR-01.2`, `FR-03.3`, `FR-03.4`).
- **Problem:** Section 4 states Fixed Expenses allows *"Edit and disable templates"*, without specifying whether templates can be deleted (when unused or ever). Additionally, `FR-01.2` requires cycle start and end dates to be editable before the first transaction, without specifying which screen exposes cycle date editing.
- **Why It Matters:** Needed before implementing the Fixed Expenses screen and Cycle management UI.
- **Exact Clarification Needed:** Confirm whether template deletion is omitted (disable-only) or supported, and specify where users edit active cycle dates before the first transaction.

---

## 3. MVP Feature Clarity Assessment

| MVP Feature (`MVP_SCOPE.md` / `PRD.md` §3) | Definition Status | Gaps Blocking Clarity |
| --- | --- | --- |
| **1. Budget Cycle** | **Partially Defined** | Expiration boundary (`C-02`), manual vs. automatic closing trigger (`C-03`), negative wallet carry-forward (`C-04`), date-locking trigger (`M-04`), new cycle dates (`M-06`), Historical Cycles UI (`M-10`). |
| **2. Income Management** | **Mostly Defined** | Opening/Carried Balance mutability (`M-04`), transaction date bounds (`M-05`), input precision (`M-08`), default seeded income sources & category management (`M-09`). |
| **3. Expense Management** | **Partially Defined** | Partial payment status (`C-01`), template `Due Date` & mid-cycle activation, overpayment, payment edit/delete, skip-after-partial-payment, un-skip (`M-03`), transaction date bounds (`M-05`), template deletion (`M-11`). |
| **4. Wallet & Balance** | **Mostly Defined** | Negative `WalletBalance` handling (`C-04`). |
| **5. Financial Dashboard** | **Partially Defined** | Expense Summary scope & empty/rounding rules (`M-07`), scope boundary between interactive chart/drill-down and `MVP_SCOPE.md` exclusions (`C-05`, `S-02`). |
| **6. Safe to Spend** | **Partially Defined** | `DailyAverage` behavior when `RemainingDays <= 0`, `SafeToSpend < 0`, rounding, and timezone (`M-02`); undefined optional minimum daily spending setting (`S-01`). |

---

## 4. Verification of Business Rules Against the PRD

Every rule in `BUSINESS_RULES.md` was checked against `PRD.md` (`FR-01`–`FR-06` and `BR-01`–`BR-16`):

| `BUSINESS_RULES.md` Section / Rule | Alignment with `PRD.md` | Finding / Discrepancy |
| --- | --- | --- |
| **General** (EGP only, Local-first, One active cycle, One cycle per transaction, Closed cycles read-only) | Matches `PRD.md` Table, `FR-01`, `FR-01.3`, `FR-01.7`, `BR-01`–`BR-03`, `BR-10`. | Aligned. |
| **Wallet** (Formula, Opening/Carried Balance not earned income, Pending doesn't reduce Wallet, Only actual payments reduce Wallet) | Matches `PRD.md` `FR-02.4`, `FR-02.5`, `FR-04.1`, `FR-04.2`, `BR-04`–`BR-07`. | Aligned, except `WalletBalance < 0` is unaddressed in both docs (`C-04`). |
| **Safe to Spend** (Formula, never blocks transactions, negative allowed, skipped excluded from pending obligations) | Matches `PRD.md` `FR-03.7`, `FR-06.1`, `FR-06.2`, `BR-08`, `BR-12`. | Aligned. Note: `BUSINESS_RULES.md` omits `FR-06.3` (`DailyAverage`). |
| **Fixed Expenses** (`Paid, Pending, Skip`; partial payments; actual deducted; remainder stays Pending; Skip removes remainder; No debt tracking; templates generate occurrences; template edits don't modify existing occurrences) | Mostly matches `PRD.md` `FR-03.4`–`FR-03.9`, `BR-09`, `BR-11`, `BR-14`, `BR-15`. | **Mismatch 1 (`[Important]`):** `BUSINESS_RULES.md` states *"Templates generate occurrences in new cycles"* without `PRD.md` `BR-14`'s condition *"only when active"*. **Mismatch 2 (`[Critical]`):** Both docs conflict internally on partial-payment status (`C-01`). |
| **Budget Cycles** (Dates editable before first tx / immutable after; No grace period; closing creates next cycle; carry-forward `[0, wallet]`; auto-closing uses full wallet; closing executes once) | Mostly matches `PRD.md` `FR-01.2`–`FR-01.6`, `BR-16`. | **Mismatch 3 (`[Important]`):** `BUSINESS_RULES.md` adds *"No grace period"*, which is not explicitly stated or defined in `PRD.md` (and `BUSINESS_RULES.md` omits `FR-01.2`'s `start_date <= end_date` rule). Also shares `C-02`, `C-03`, `C-04`. |
| **Transactions** (Editable/deletable in active cycle; closed cycle immutable; consistent recalculation) | Mostly matches `PRD.md` `FR-01.7`, `FR-02.6`, `FR-03.1`, `FR-04.3`, `BR-10`, `BR-13`. | **Mismatch 4 (`[Critical]`):** `BUSINESS_RULES.md` broadly states *"Transactions can be edited or deleted while their cycle is active"*, whereas `PRD.md` specifies this for earned income (`FR-02.6`) and variable expenses (`FR-03.1`), leaving `Opening Balance`, `Carried Balance`, and `Fixed Payments` ambiguous (`M-04`, `M-03`). |

### B-01 — `[Important]` Minor Rule Omissions and Additions Between `BUSINESS_RULES.md` and `PRD.md`
- **Affected Document & Section:** `BUSINESS_RULES.md` (`Fixed Expenses`, `Budget Cycles`, `Safe to Spend`); `PRD.md` (`FR-01.2`, `FR-01.4`, `FR-06.3`, `BR-14`).
- **Problem:** `BUSINESS_RULES.md` omits the `"only when active"` qualifier from `BR-14`, omits `start_date <= end_date` (`FR-01.2`) and `DailyAverage` rules (`FR-06.3`), and introduces `"No grace period"` which has no explicit definition in `PRD.md`.
- **Why It Matters:** Implementers treating `BUSINESS_RULES.md` as authoritative could generate occurrences from disabled templates or interpret `"No grace period"` differently than intended in `FR-01.4`.
- **Exact Clarification Needed:** Confirm `BUSINESS_RULES.md` should include `"only when active"` per `BR-14` and `start_date <= end_date`, and clarify what `"No grace period"` means operationally relative to `FR-01.4` and `FR-01.6`.

---

## 5. Unnecessary Features or Scope Creep

### S-01 — `[Deferred]` Optional Minimum Daily Spending Preference and `Settings` Supporting Screen
- **Affected Document & Section:** `PRD.md` Section 4 (`Application Structure & Navigation`), Section 5 (`FR-06.3 — Daily Spending Indicator`); `MVP_SCOPE.md` (`Included`, `Product Principle`).
- **Problem:** `PRD.md` `FR-06.3` mentions *"An optional minimum daily spending preference may be introduced in settings,"* and Section 4 lists `settings` as a supporting screen. No other settings exist in the MVP (currency is fixed to EGP, no auth, no cloud sync), and `MVP_SCOPE.md` lists no Settings feature while emphasizing *"Simplicity takes priority over feature quantity."*
- **Why It Matters:** Introducing a Settings screen for a single undefined optional preference adds UI and persistence overhead unrelated to the core 5-second-rule MVP.
- **Exact Clarification Needed:** Confirm that the optional minimum daily spending preference (and a dedicated `settings` screen if it has no other MVP controls) can be deferred beyond MVP.

### S-02 — `[Deferred]` Interactive Category Chart & Drill-Down Complexity vs. `MVP_SCOPE.md`
- **Affected Document & Section:** `PRD.md` Section 5 (`FR-05.4 — Expense Summary`); `MVP_SCOPE.md` (`Excluded` — `Spending Insights as a separate feature`, `Advanced Reports`).
- **Problem:** `FR-05.4` specifies an interactive chart with category percentages and clickable drill-down to category transactions. While a high-level category breakdown supports the Dashboard, building interactive charting and drill-down filtering approaches the analytical features excluded by `MVP_SCOPE.md` and adds extra UI scope before core balance/obligation tracking is validated.
- **Why It Matters:** Clarifying whether a simpler static category summary suffices for v1 prevents UI over-engineering while staying faithful to the 5-second rule.
- **Exact Clarification Needed:** Confirm whether interactive chart behavior and category drill-down (`FR-05.4`) are strictly required for v1 or can be simplified/deferred beyond MVP (keeping a simple category summary if desired).

---

## 6. User Scenario Coverage Check

`PRD.md` Section 7 defines Scenarios A–H (`First-Time Setup`, `Add Income`, `Add Variable Expense`, `Pay Fixed Expense`, `Partial Payment`, `Skip Fixed Expense`, `Cycle Closing`, `Automatic Cycle Closing`).

### U-01 — `[Important]` Missing User Scenarios in `PRD.md` Section 7 for Core MVP Flows
- **Affected Document & Section:** `PRD.md` Section 7 (`Main User Scenarios`) vs. Section 5 (`FR-01.2`, `FR-01.7`, `FR-02.6`, `FR-03.1`–`FR-03.4`, `FR-05.4`, `FR-05.5`, `FR-06.2`).
- **Problem:** Scenarios A–H omit several primary MVP behaviors defined in `FR-01`–`FR-06`:
  1. **Edit / Delete Income or Variable Expense** (`FR-02.6`, `FR-03.1`, `BR-13`) — *(covered in `USER_FLOWS.md` #8, missing from `PRD.md` §7)*.
  2. **Create / Edit / Disable Fixed Expense Template** after onboarding, confirming existing cycle obligations remain unchanged (`FR-03.3`, `FR-03.4`, `BR-15`).
  3. **Modify Active Cycle Dates Before First Transaction** and verify immutability afterward (`FR-01.2`).
  4. **Negative Safe to Spend Flow** — recording an expense exceeding `SafeToSpend` and verifying non-blocking behavior and negative display (`FR-06.2`, `BR-12`) — *(partially noted in `USER_FLOWS.md` #4, missing from `PRD.md` §7)*.
  5. **View Historical Closed Cycle** and verify read-only enforcement (`FR-01.7`, `BR-10`).
  6. **Create Custom Expense Category** (`FR-03.2`) and **View Dashboard Income/Expense Summaries** (`FR-05.4`, `FR-05.5`).
- **Why It Matters:** Acceptance scenarios in `PRD.md` are used to verify completeness of core requirements and test cases; missing scenarios leave edge and mutation flows unverified at the PRD level.
- **Exact Clarification Needed:** Confirm whether Scenarios for (1) Transaction Edit/Delete, (2) Fixed Template Management, (3) Pre-Transaction Cycle Date Editing, (4) Negative Safe to Spend, (5) Historical Cycle Viewing, and (6) Custom Expense Category Creation should be added to `PRD.md` Section 7 (and where applicable, `USER_FLOWS.md`).
