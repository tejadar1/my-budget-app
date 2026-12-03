# Change impact

Every change to Upside starts here. Before writing code, list what the change
touches; after, prove each of those places still agrees. Nothing ships on a
change whose impact wasn't written down.

## The checklist (in every commit message that changes behavior)

1. **What changes**: the rule, in one sentence.
2. **Shared calculations touched**: find them in the map below.
3. **Every screen that reads them**: from the map; open each and decide
   whether its number *should* change. Write down the ones that shouldn't.
4. **Past months**: does a finished month's number move? (It mustn't, unless
   that's the point.) Snapshots, recaps and trends read past months.
5. **Counts and shortcuts**: anything that counts or summarises the same
   thing separately (attention badges, "things to decide", Start the month)
   must use the one shared count, not its own copy.
6. **Undo / sync**: a new stored field merges between two phones
   (`Merge.swift`) and undoes exactly (`undoable`).
7. **Tests**: a focused test for the rule, a cross-screen check that the
   numbers agree, and the rule added to `docs/LOGIC.md`.
8. **Release notes**: one plain line.

## Map: shared calculations → where they're read

The money numbers come from a few functions. Change one and every file listed
reads the new value. (Regenerate: `scripts/impact-map.sh`.)

| Calculation | What it is | Read by |
|---|---|---|
| `monthPlan(_:)` | income − bills − savings − cards − trips − goals − pay-backs = to spend; left to spend | Budget card, Plan, Bills, Income, Goals, Savings, Cards check, Recap, Pace, Over the plan, Adjust limit, Save first, Alerts, Wrap up, Start the month |
| `billLines(_:)` | each bills category: paid + still to come | `monthPlan` (so everything above), Bills |
| `averageSpent(_:before:)` | a category's usual (3 months, stopped bills left out) | Budget rows, Plan sliders, category page, Adjust limit, limits from averages, Over the plan, Cover, Save first, essentials (emergency fund), Trends, Recap, off-plan, `monthPlan` |
| `recurringCharges()` | the bills and subscriptions found | Bills, `billLines`, subscription questions, alerts, Trips, stopped bills |
| `spent(_:in:)` / `totalSpent(in:)` / `categoryAmounts(in:)` | what a category / the month spent (refunds net; transfers, business, trips out) | nearly everything, including Where it goes (Trends) and the category page's take-home share; changes here are the widest |
| `limit` / `plannedLimit` | a category's limit this month (cover and rollover included) | Budget, category page, Adjust limit, Over the plan, Cover, Plan, repeat overruns, rollover |
| `committedSpending(in:)` | what limits will use (or spent, where more) | Plan, Budget's "not in a limit", Adjust limit |
| `monthCheckIn()` / `CheckIn.decisions` | Wrap up: leftover, overspent, savings/cards short, repeat overruns | Wrap up, Budget's attention row, Start the month |
| `savedAndInvested(in:)` / `extraCardPayoff(in:)` | what was actually saved / paid down | Savings card, Goals, Recap, Trends (incl. Where it goes' Saved), Pace, Wrap up |
| `paybackDue(in:)` | overspending paid back this month | `monthPlan` |

## Guards that run on every change

- `BudgetInvariantTests`: 200 random households, 80 random actions each;
  every screen's numbers must agree, the past mustn't move, undo is exact.
  Households include reworded bills, same-company fees and premiums, and
  every newer feature (pay-backs, stopped bills, labels, Fit my limits,
  Wrap up); a payment belongs to at most one bill.
- Code coverage: CI publishes `coverage.txt` (previews-native) with how much
  of each file the tests run. A new rule ships with a test that runs it.
- The unit test for each rule in `docs/LOGIC.md`.
- 14 end-to-end flows and Apple's accessibility audit.
