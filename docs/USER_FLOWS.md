# Masroofy — User Flows

## 1. First-Time Onboarding
1. User opens the app for the first time.
2. Welcome screen explains the app in one line; user taps Start.
3. Continue to "Create first cycle" (flow 2).
4. User enters Opening Balance (existing money, may be 0; if 0, no opening balance record is created).
5. User optionally adds income sources and fixed expense templates (`default_amount > 0`; templates can be disabled when no future occurrences are wanted).
6. App opens the Dashboard.

Result: Wallet Balance, Safe to Spend, and cycle dates are visible immediately.

## 2. Create First Cycle
1. User chooses a start date (cannot be in the future: `start_date <= local_today`).
2. App prefills the end date with the last day of the selected start date's calendar month, keeping it editable.
3. Validation: `start_date <= end_date`.
4. Selected end date is inclusive; the cycle expires at 00:00 on the following day.
5. User confirms; the cycle becomes active; active fixed templates generate occurrences (any template `due_day` `1–31` is resolved to a `due_date` for this cycle, clamped to month length, or set to the cycle's `end_date` if outside the custom first cycle's range, without modifying the template's `due_day`). Templates created or re-enabled mid-cycle (after an active cycle has started) do not generate occurrences in the current cycle and start from the next active cycle.

## 3. Add Income
1. Dashboard / Transactions → Add Income.
2. Enter amount (`> 0`, up to 2 decimal places).
3. Select an active income source or create a new one inline.
4. Date defaults to today; must satisfy `active_cycle.start_date <= date <= MIN(active_cycle.end_date, local_today)`; optional note.
5. Confirm → Wallet Balance and Safe to Spend update.

## 4. Add Variable Expense
1. Add Expense.
2. Enter amount (`> 0`, up to 2 decimal places) and select an active category.
3. Date defaults to today; must satisfy `active_cycle.start_date <= date <= MIN(active_cycle.end_date, local_today)`; optional description.
4. Confirm → Wallet Balance decreases (negative `WalletBalance` is allowed and never blocked); Safe to Spend and Daily Average update.
5. If Safe to Spend or Wallet Balance becomes negative, both Safe to Spend and Daily Average are shown clearly; the transaction is never blocked.

## 5. Pay Fixed Expense
1. Fixed Expenses (or Dashboard pending list) → select a Pending obligation.
2. Mark as Paid → amount defaults to the remaining amount; user confirms or edits (overpayment above `remaining` is allowed; date bounded to `[active_cycle.start_date, MIN(active_cycle.end_date, local_today)]`).
3. App records full payment amount and payment date.
4. If `total_paid >= expected_amount`, `remaining` floors at `0` and status becomes `Paid`; Wallet Balance and Safe to Spend update.

## 6. Partial Fixed Expense Payment
1. Obligation expected: 1,000 EGP.
2. User enters 700 EGP and confirms.
3. Wallet decreases by 700.
4. 300 EGP remains Pending and stays in Pending Obligations.
5. User can pay the rest later, or Skip the remainder.

## 7. Skip & Un-Skip Fixed Expense
1. Open a Pending obligation → Skip → Confirm.
2. Any prior partial payments remain in `transactions` and keep their Wallet Balance impact; only the unpaid remainder leaves Pending Obligations.
3. The template stays active for future cycles.
4. To undo during the same active cycle, open the Skipped obligation → Un-skip; status is restored to `Pending` or `Paid` based on `total_paid` vs. `expected_amount`.

## 8. Edit / Delete Transaction
1. Transactions (filtered by `All`, `Income` [earned income only], or `Expenses`) → select any transaction (`opening_balance`, `income`, `carried_balance`, `variable_expense`, or `fixed_payment`) → Edit or Delete.
2. Only available while its cycle is active; closed-cycle transactions are read-only.
3. Edit: change fields and save. Delete: confirm (deleting a transaction never unlocks first-cycle dates once locked; editing/deleting a `fixed_payment` atomically recalculates occurrence totals and syncs `Pending` ↔ `Paid`).
4. Wallet Balance, Safe to Spend, Daily Average, and summaries are recalculated.

## 9. Automatic Cycle Transition
1. A budget cycle expires automatically at 00:00 on the day after its inclusive end date.
2. When the user opens or resumes the app in the immediately following cycle, no manual cycle-closing confirmation is required.
3. The expired cycle closes automatically (becoming read-only) using its latest recorded data.
4. No balance is carried forward automatically.
5. The new cycle becomes active aligned to the next calendar month (starting on the 1st day and ending on the last day of that month; February uses 28 or 29 days depending on the year; no fixed 30-day duration and no carried-over custom start/end dates from the first cycle), active fixed templates generate fresh occurrences (resolving each `due_date` independently for that month, clamping `due_day` to the month's last day when needed), and the user lands on the Dashboard.

## 10. Returning After an Absence (Skipped Cycles)
1. User's last active cycle expires (e.g., January).
2. User does not open the app during one or more complete budget cycles (e.g., February and March).
3. User opens the app in a later cycle (e.g., April).
4. The previous active cycle (January) is closed as read-only.
5. Missed complete months (February and March) are treated as Skipped:
   - No cycle records or financial transactions are created for skipped months.
   - Fixed-expense obligations for skipped months are ignored and not accumulated.
   - No balances are carried forward automatically.
6. The current calendar month (April 1–April 30) becomes the active cycle, and only April's fixed-expense occurrences are generated from active templates.

## 11. Manual Carried Balance
1. In the active cycle, the user chooses to add an incoming transaction and classifies it as Carried Balance.
2. The user enters the amount manually (balances from previous cycles are never carried forward automatically).
3. The Carried Balance increases the current cycle's Wallet Balance and is displayed separately from earned income.

## 12. Disable or Delete Fixed Expense Template
1. User selects a fixed expense template to disable or delete.
2. If the template has never generated any `fixed_occurrences`, it may be permanently deleted.
3. If the template has generated at least one occurrence, permanent deletion is disallowed; the user can only disable it (`is_active = false`), preserving all historical occurrences and payment transactions.

## 13. First-Cycle Date Edit, No-Active-Cycle Gap, Historical Cycles & Category Management
1. **Edit First-Cycle Dates:** On Dashboard, tap the cycle date area while `dates_locked = false` to edit `start_date` (`<= local_today`) and `end_date` (`start_date <= end_date`).
2. **No-Active-Cycle Gap:** Between an early-ending first cycle and the 1st of the next calendar month, Dashboard displays the next cycle start date, disables financial transaction creation, and omits active-cycle `DailyAverage`.
3. **Historical Cycles:** Open Historical Cycles from Dashboard to view read-only closed cycle summaries and transactions.
4. **Categories & Income Sources:** Create, rename, archive (hidden from new pickers; existing active templates still generate occurrences; historical records stay readable), or permanently delete (only if never referenced). Default seeded items follow the same rules.
