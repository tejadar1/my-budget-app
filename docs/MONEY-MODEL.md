# The money model: where every dollar of overspending goes

This is the design every overspending, leftover and month-end feature must
follow. The practices behind it are in `PRINCIPLES.md`. Change this document first, then the code. If a request seems to need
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
| After Wrap up | Month ended **under** | It covers this month's overspending first; Needs attention offers to move the rest to savings, or leave it | `leftoverNudge`, `moveLeftoverToSavings` |
| Wrap up | Month ended **over** (nothing covered it) | Pay it back next month, or spread (≤6 months, each share <20% of to-spend), or "Savings covered it" | `payBackOverspending` |
| Wrap up | **Savings, cards, trips or goals covered** overspending | One step: make it all up next month (from next month's spending money), or let it go | `makeUpUsed`, `letGo(.used)` |
| Wrap up | Card paydown **not paid** (money still in checking) | Pay it next month (carried in, spending money unchanged), or skip | `catchUp(.cards)` |
| After Wrap up | Savings **not moved** | Part of the same nudge: move it this month (carried in), or leave it | `leftoverNudge` |
| Wrap up | A category over **2–3 months running** | Bring it down (first when tight), ease down halfway, or raise if it fits | `answerRepeatOverrun` |
| Next month | | To spend = income − bills − savings − cards − trips − goals − pay-backs + carried in + rollovers | `monthPlan` |

**Carried in vs. paid back.** Money still in checking (unmoved savings,
leftover) is *carried in*: next month's spending money stays the same. Money
that was spent (overspending, a priority that covered it) is *paid back*:
next month's spending money is that much less.

## Measure vs. plan (Dec 2026)

Follows `PRINCIPLES.md` (6: measure; 1–4: plan).

- **Measure:** saved in a month = income − everything spent (trips
  included), wherever the money sits: `saved(in:)`. The recap, the year,
  cash flow and Where it goes use it. "Moved to savings & investing"
  (`savedAndInvested`) is shown on its own, as where some of it went.
- **Plan:** Savings and Trips stay separate. The trip fund is a sinking
  fund: it fills each month and trip purchases draw it down (even when the
  money sits in your regular savings accounts), so a trip isn't counted
  against savings in the plan. This month's savings card tracks what's been
  moved toward the plan's savings.
- **Leftover and unmoved savings:** not Wrap up questions (they're already
  saved, by the measure). Needs attention offers to move them ("give every
  dollar a job"): `leftoverNudge`. Moving adds them to this month's savings
  target and carries them in, so spending money doesn't change; leaving
  them in checking changes nothing. Either way, the part of the leftover
  that this month's overspending needs keeps covering it.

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
