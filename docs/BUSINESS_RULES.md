# Masroofy — Business Rules

## General
- Currency: EGP only.
- Local-first application.
- One active budget cycle at a time.
- Every transaction belongs to one cycle.
- Closed cycles are read-only.

## Wallet
Wallet Balance =
Opening Balance + Earned Income
+ Carried Balance - Paid Expenses

- Opening Balance is not earned income.
- Opening Balance of 0 EGP creates no opening balance record (zero is treated as no opening balance).
- Opening Balance can be edited or deleted while its first cycle is active; closed cycles remain read-only.
- Carried Balance is a separate incoming transaction in the current cycle.
- User may manually add an amount and classify it as Carried Balance.
- Carried Balance increases Wallet Balance, and is not earned income.
- Never automatically carry forward the previous cycle's balance.
- Pending expenses do not reduce Wallet Balance.
- Only actual payments reduce Wallet Balance.
- `WalletBalance` may become negative; real financial transactions are never blocked due to insufficient balance.

## Safe to Spend
Safe to Spend = Wallet Balance - Pending Obligations

- Safe to Spend never blocks transactions.
- Negative values are allowed and displayed clearly (never replaced with zero).
- `DailyAverage = SafeToSpend / RemainingDays` (`RemainingDays` includes today) is rounded to the nearest piastre using standard Dart rounding (including negative values).
- Skipped expenses are excluded from pending obligations.

## Fixed Expenses
- Statuses: Paid (`total_paid >= expected_amount`), Pending (`total_paid < expected_amount`), Skip.
- Partial payments and overpayments are supported (record full payment, floor `remaining` at `0`, mark `Paid` when `total_paid >= expected_amount`).
- Only the actual paid amount is deducted from Wallet Balance.
- Remaining unpaid amount stays Pending.
- Individual `fixed_payment` transactions can be edited or deleted while the cycle is active, atomically recalculating totals and synchronizing status.
- Skip removes only the unpaid remainder from obligations; any prior partial payments remain in Wallet Balance.
- Skipped occurrences can be un-skipped during an active cycle, restoring status (`Pending` or `Paid`) based on `total_paid` vs. `expected_amount`.
- No debt tracking.
- Templates generate occurrences in new cycles only when active.
- Creating a new template or re-enabling a disabled template during an active cycle does not generate an occurrence in the current cycle (no retroactive occurrence generation); both start generating occurrences from the next active cycle.
- A fixed expense template can be permanently deleted only if it has never generated any occurrences; if it has generated at least one occurrence, permanent deletion is disallowed and the user can only disable it.
- Disabling a template preserves all historical occurrences and their related payment transactions for financial integrity.
- Template `default_amount` must always be strictly greater than zero (`> 0`); zero-value fixed expense templates are invalid.
- Users can disable a template when they do not want it to generate future occurrences.
- Template edits do not modify existing occurrences.
- Template `due_day` (`1–31`, optional) is preserved as stored and never modified during occurrence generation.
- Each occurrence's `due_date` is calculated independently for its cycle, clamped to the target month's last day if `due_day` exceeds the month's length (e.g., `31` → Feb `28` or `29`).
- For the custom first cycle only, if the calculated `due_date` falls outside `[start_date, end_date]`, the occurrence `due_date` is set to the cycle's `end_date`.

## Budget Cycles
- User chooses both the start date and end date of the first budget cycle (`start_date` cannot be in the future).
- End date of the first cycle is prefilled with the last day of the selected start date's calendar month and remains editable before creating the cycle.
- Budget cycles progress automatically according to their scheduled dates, independently of whether the user opens the app.
- End date is inclusive: the cycle remains active throughout the entire end date.
- Cycle expires automatically at 00:00 on the day immediately following its end date.
- No manual cycle-closing confirmation is required.
- Closed cycles become read-only.
- First-cycle start and end dates are editable from the Dashboard cycle date area before any financial transaction has ever been recorded (`dates_locked = false`).
- Creating the first financial transaction permanently locks first-cycle start and end dates; deleting that transaction later does not unlock them.
- During a no-active-cycle gap (between an early-ending first cycle and the 1st of the next calendar month), display the next cycle start date, disable financial transaction creation, and do not calculate active-cycle `DailyAverage`.
- No grace period.
- All subsequent cycles must align with calendar months.
- Each subsequent cycle starts on the first day of the next calendar month and ends on the last day of that same calendar month.
- February automatically uses 28 days, or 29 days in a leap year.
- Do not use a fixed 30-day duration.
- Do not carry forward custom start or end dates from the first cycle.
- Closing must not execute twice.

## Skipped Cycles
- If the user does not open the app during one or more complete budget cycles, those months are considered Skipped.
- Do not create actual cycle records or financial transactions (income, expense, or fixed-expense occurrences) for skipped months.
- Ignore fixed-expense obligations for skipped months (do not accumulate obligations across missed months).
- No automatic balance carry-forward.
- Fixed-expense templates remain active and generate occurrences in the next active cycle.

## Transactions
- Monetary inputs accept up to two decimal places, stored as integer piastres, with trailing `.00` hidden in display formatting.
- Transaction `date` must satisfy `active_cycle.start_date <= date <= MIN(active_cycle.end_date, local_today)` using the injected `Clock`.
- Transactions (`income`, `variable_expense`, `carried_balance`, `opening_balance`, `fixed_payment`) can be edited or deleted while their cycle is active.
- Transactions in closed cycles cannot be modified.
- Categories and income sources can be created, renamed, archived (hidden from new pickers; existing active templates still generate occurrences; historical records stay readable), and permanently deleted only if never referenced. Default seeded categories/sources follow the same rules.
- All financial calculations must be recalculated consistently.
