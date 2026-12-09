# The money model: where every dollar of overspending goes

This is the design every overspending, leftover and month-end feature must
follow. Change this document first, then the code. If a request seems to need
a new mechanism, check here whether an existing step already does it.

## Principles

1. **Spent money is always counted.** A category counts its limit or what's
   spent, whichever is more (`committedSpending`). Lowering a limit never
   makes money already spent disappear.
2. **Overspending stays on show.** A category past its limit shows "over" in
   red for the rest of the month, however it's paid for.
3. **Every dollar over gets exactly one source,** chosen once:
   money no limit uses → a priority you chose (savings, cards, trips, goals)
   → next month's spending money. Nothing is paid twice, nothing is dropped.
4. **The month is settled once, at Wrap up,** in one place, with the math
   shown. Mid-month choices are remembered and Wrap up finishes them.
5. **Taking from a priority is a loan unless you say otherwise.** Savings,
   goals, trips or card paydown that covered overspending are offered back
   at Wrap up; "Let it go" makes the cut permanent.
6. **The past doesn't move.** A finished month keeps its plan, spending and
   the choices made for it; settling it only changes the months after.
7. **Next month starts from your plan,** minus pay-backs and make-ups you
   chose, plus last month's leftover you gave a job.

## The ledger: one month, start to finish

| When | Situation | What happens | Code |
|---|---|---|---|
| During | A category goes over | Shows over; counted at what's spent | `overruns`, `committedSpending` |
| During | There's money no limit uses | It covers the overspending first, automatically | `overrunCost.fromUnassigned` |
| During | Still short | Over the plan: pick savings, cards, trips or goals (this month only, Undo) | `payForOverspending` |
| During | One limit is too small | Adjust limit: raise it, lower another (or a priority) | `adjustLimit` |
| Wrap up | Month ended **under** | Leftover covers this month's overspending first; the rest → savings, cards, or keep | `useLeftover` |
| Wrap up | Month ended **over** (nothing covered it) | Pay it back next month, or spread (≤6 months, each share <20% of to-spend), or "Savings covered it" | `payBackOverspending` |
| Wrap up | **Savings, cards, trips or goals covered** overspending | One step: make it all up next month (from next month's spending money), or let it go | `makeUpUsed`, `letGo(.used)` |
| Wrap up | Savings/cards **not moved** (money still in checking) | Move it next month (carried in, spending money unchanged), or skip | `catchUp(.savings/.cards)` |
| Wrap up | A category over **2–3 months running** | Bring it down (first when tight), ease down halfway, or raise if it fits | `answerRepeatOverrun` |
| Next month | | To spend = income − bills − savings − cards − trips − goals − pay-backs + carried in + rollovers | `monthPlan` |

**Carried in vs. paid back.** Money still in checking (unmoved savings,
leftover) is *carried in*: next month's spending money stays the same. Money
that was spent (overspending, a priority that covered it) is *paid back*:
next month's spending money is that much less.

## Trip money kept in savings

Trip money usually goes into the same savings accounts as savings, and
trips are paid back out of them. Unless the trip fund follows its own
account, savings is counted in one place, `savedAndInvested`, like this:

- **Money in:** savings first, up to the plan's savings; then trips, up to
  the trip fund's monthly amount; anything beyond is savings again. Move
  $620 with $320 savings and $300 trips planned: $320 saved, $300 for trips.
- **Money out:** up to what trips cost this month and last (a trip put on
  a card is paid off later) is trip money, not savings going down. Anything
  taken out beyond that still counts against savings.

Nothing else changes: the plan still takes savings and trips off the top,
and the trip fund's balance is worked out as before.

## Decided (Dec 2026)

- **All priorities are loans.** Savings, goals, trips and card paydown that
  covered overspending are offered back at Wrap up, not only savings.
- **One story at Wrap up.** Everything that covered last month's
  overspending is one step ("$X of savings and $Y toward goals paid for
  overspending: make it all up?"), with Make it all up or Let it go.
- **Over the plan stays** mid-month, so the month shows where the money came
  from; Wrap up then settles it.
- **Overspending stays on show.** A limit below what's spent doesn't hide
  it (a change that did was reverted).

## Tests that hold this model

`docs/LOGIC.md` lists each rule with its test; the random-household tests
check principles 1, 3 and 6 after every step.
