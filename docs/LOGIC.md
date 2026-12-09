# Upside: how the money works

The rules every screen follows, and the test that holds each one. If a rule
here and the app ever disagree, the app is wrong. Amounts are cents.

## The month

| Rule | Checked by |
|---|---|
| **To spend** = income + money carried in − overspending paid back − bills + bills paid from a goal − savings − card paydown − trips − goals + rolled-over limits | `testMonthPlanIsIncomeMinusBillsSavingsTripsThenSpending`, `BudgetInvariantTests.check` |
| **Left to spend** = to spend − everyday spent | `check` (every household, every step) |
| **Spent** is the sum of each category's spending; a refund nets out inside its own category | `testARefundWithNothingBoughtYetDoesntMakeCategoriesDisagreeWithTheTotal`, `check` |
| Transfers, business purchases and paychecks are never spending; transfers and business are never income | `check`, random action "a transfer or business purchase" |
| A new purchase moves spent, everyday spent and left to spend by exactly its amount | `testAPurchaseAddsExactlyItsAmountEverywhere` |
| Income to plan on: the amount you typed, else your usual; extra income counts only once it has a job | `testBudgetAndPlanCountIncomeTheSameWay`, `testPlannedIncomeAndWhenMoreComesIn` |
| Usual income is a typical paycheck (lower quarter), per source; a source quiet for 5 weeks (3 for weekly) stops counting, unless it paid this month or you said it's still paying | `testUsualPayIgnoresOvertimeAndTheSocialSecurityBump`, `testIncomePotAddsEachPersonAndDropsStoppedPay` |
| Last month's leftover counts toward this month's overspending first; only the rest can go to savings or cards | `testLastMonthsLeftoverCoversThisMonthsOverspendingFirst` |
| A month that ends over is paid back from the next month, or spread over up to 6 months so each share is under a fifth of a month's spending money; the shares add up exactly, and the month that went over keeps its own numbers | `testLastMonthsOverspendingIsPaidBackFromThisMonth`, `testABigOverspendIsSpreadOverMonthsThatAddUp` |
| A category over its limit 2–3 finished months in a row is asked about once at Wrap up; when last month ended over or a higher limit doesn't fit, bringing it back down comes first, and raising is offered only when it fits | `testACategoryOverMonthAfterMonthIsAskedAboutAtWrapUp` |
| Where it goes (read-only): each category's share of take-home uses Trends' income and spending, so shares add up to its total; needs + wants = spent whatever the labels; labels never change any money number | `testWhereItGoesSharesAddUpAndMatchTrends`, `check` |
| When limits don't fit, Plan says why (bills categories holding $50+ over their usual, each opening to what's counted) and Fit my limits trims *your* limits, never raising one back toward its usual; flexible categories first, at most 60%, never below what's spent | `testPlanNamesWhyLimitsDontFit`, `testFittingStartsFromYourLimitsNotYourUsual` |
| Delivery apps (DoorDash, Uber Eats, Grubhub…) are Ordering In, not Dining; once, past orders and rules move over and a Dining limit splits so the two add up to what Dining had; Ordering In counts as food eaten out | `testDeliveryAppsSortToOrderingIn`, `testPastDeliveryOrdersMoveOutOfDiningAndTheLimitSplits`, `testOrderingInCountsAsFoodEatenOut` |
| Savings is shown against what you planned, with what paid for overspending in orange; at Wrap up, savings that paid for overspending can be made up from the next month's spending money (unmoved savings is carried in instead: it's still in checking) | `testSavingsUsedForOverspendingIsMadeUpFromNextMonth`, `testMonthEndCheckInCatchesUpWhatWasntMoved` |
| A limit set below what's already spent stays a limit: the category shows over, and what's spent still counts in what limits use (each category counts its limit or what's spent, whichever is more), so the overspending comes out of money left, Over the plan's choice, or next month's pay-back | `testALimitBelowWhatsSpentStaysOverAndIsStillCounted` |
| Savings, cards, trips or goals that covered overspending are one Wrap up decision: made up this month from spending money (each back where it came from) or let go; asked once (see docs/MONEY-MODEL.md) | `testEverythingThatCoveredOverspendingIsMadeUpInOneStep`, `testSavingsUsedForOverspendingIsMadeUpFromNextMonth`, random actions |
| A finished month keeps its savings, card paydown, goals and trips as planned then | `testThePastDoesntChangeWhenSettingsDo`, `testLastMonthKeepsTheSavingsCardsAndGoalsItHad` |

## Bills

| Rule | Checked by |
|---|---|
| Is this a bill? Upside asks once about a payee charged about monthly at a regular time (2+ of the last 6 months, within 10 days) outside Bills and everyday stores, or every 3, 6 or 12 months at about the same amount. No remembers the answer and moves nothing; Yes files it in the Bills category you pick (so it's found as a bill) or sets money aside as a bill goal; Undo is exact | `testAVaryingMonthlyChargeOutsideBillsIsAskedAndYesMakesItABill`, `testNoToABillQuestionMovesNothing`, `testMonthlyZelleToAPersonIsAsked`, `testEverydayStoresAreNeverAsked`, `testAQuarterlyBillIsOfferedMoneySetAside`, random actions |
| A bill's usual counts its payments under any wording from the same company in its category, at about the same amount (within 30%), unless another bill there is from that company or it's one price of a store; so a changed bank wording isn't held again as an unknown bill, and a different charge from that company still is | `testABillWhoseWordingChangedIsntHeldTwice`, `testADifferentChargeFromTheSameCompanyIsStillHeld` |
| A stopped bill leaves its category's usual from the month it stops, on every screen (Budget, Plan, Bills, limits, essentials): found by its payments in that category at any price, any wording of its company, whatever category it was in when stopped; earlier months keep it | `testAStoppedBillLeavesItsCategorysUsualWhereverItWasSorted`, `testAStoppedLoanLeavesTheUsualUnderAnyWordingOrPrice`, `testAStoppedSubscriptionLeavesItsCategorysUsualEverywhere`, `testStoppingOneOfAStoresSubscriptionsKeepsTheOther`, `testStoppingABillFreesItsMoneyRightAway` |
| A bill is a payee charged about monthly; in a Bills category whatever the amount, elsewhere at a steady price | `testFindsBillsPriceIncreasesAndNewSubscriptions`, `testUtilitiesThatVaryAreDoneOnceTheUsualBillsArePaid` |
| A bills category holds: known bills at what's paid (or their latest amount while due), plus the part of its usual those bills don't explain | `testUtilitiesThatVaryAreDoneOnceTheUsualBillsArePaid`, `testBillsCountAtLeastTheirUsualAmount` |
| Paid under another name (same company, or its category for about its amount) counts as paid; a look-alike in another category doesn't | `testABillPaidUnderAnotherNameCountsAsPaid`, `testABillPaidThroughBillPay…`, `testAShirtIsntAWaterBill` |
| Paid, Paid for the month and Stop free the money; Restart and Undo put it back exactly | `testABillYouSayIsPaidStopsBeingDue`, `testStoppingABillFreesItsMoneyRightAway`, `testEveryOneTapChangeUndoesExactly` |
| Expected is never less than paid; bills paid add up | `check` |

## Limits and overspending

| Rule | Checked by |
|---|---|
| What limits use = each limit (a $0 limit is $0), or what's spent where that's more; Budget, Plan and Over the plan agree | `check`, `testALimitLoweredToZeroCountsAsZeroEverywhere` |
| Plan starts from Budget's exact to spend and adds only what you change | (by construction in `PlanView.numbers`) |
| What has to give = what limits use − to spend, to the nearest dollar | `check`, `testWhatHasToGiveIsRoundedLikeTheOverrunItself` |
| Choices: goals, trips, cards, savings; never more than each has; last choice first; nothing is taken on its own | `check`, `testOverspendingSaysWhatHasToGiveBottomOfThePlanFirst`, `testTheLastChoiceComesFirstNextTime` |
| A choice always helps, the category stays over, and Undo restores everything | random actions "choose" and "choose, then undo" |
| Adjust limit fits as it says, including at $0 | random action "adjust", `testAZeroLimitIsZeroWhetherForThisMonthOrFromNowOn` |
| Needs attention matches Over the plan, category by category | `check` |

## Bank sync and two phones

| Rule | Checked by |
|---|---|
| The same bank data twice changes nothing; a pending charge goes once its final charge arrives | `testABankSyncAppliedTwiceChangesNothing`, `testAPendingChargeGoesOnceItsFinalChargeArrivesHoweverOld` |
| A paycheck is never a transfer; your own "not spending" choice stays | `testAPaycheckIsNeverATransfer…`, `testADepositYouMarkedNotSpendingStaysThatWay` |
| The transfer check settles (twice = once) and never touches income | random action "sync" |
| Two phones merge field by field: each phone's change survives the other's refresh | `testOnePhonesRefreshDoesntWipeTheOthersBusinessOrIncome`, random action "the other phone" |

## End to end (the app on sample data)

Stop a bill and restart it; stop one and Undo from the toast; choose what
gives and undo; open Income from Budget; take an income source out and put
it back; open Trips; Start the month; Saving & trips; Adjust limit from a
category; answer a subscription question; How Upside works from Settings and
from Learn more. (`UpsideUITests`)

- **The year's ring adds up to the year's spending.** Every category, one Trips slice (trips plus Travel), and anything not sorted, biggest first; small ones fold into "Everything else". Test: `testYearRingAddsUpToTheYearsSpending`.
- **Cash flow adds up on both sides.** Spending is the same "spent" every screen uses; saved is what wasn't spent. More out than in shows as a source ("From savings"), never a negative saved. Tests: `testCashFlowBothSidesAddUp`, `testCashFlowShowsAShortfallAsASource`.
- **The bills calendar holds exactly the Bills list.** Paid bills on the day paid, the rest on the day due, each once. Test: `testBillCalendarMatchesTheBillsList`.
- **Net worth over time ends at today's net worth.** Months seen at the bank use that; earlier months undo transactions since (marked estimated). Hidden accounts stay out. Test: `testNetWorthHistoryGoesBackFromToday`.
- **Notes are yours.** Trimmed, cleared when blank, searchable, and kept through a bank sync and a merge between phones. Test: `testNotesAreSearchableAndSurviveAMerge`.
- **The export adds up.** One row per transaction, one per part when split; amounts total the transactions. Test: `testExportIsASpreadsheetThatAddsUp`.
- **Saved = income − spent (measure); savings and trips stay separate (plan).** Saved in a month is what came in minus everything spent, wherever it sits; the recap, year, cash flow and Where it goes agree. The trip fund still fills monthly and trips draw it down. Tests: `testSavingsIsWhatWasntSpentWhereverItSits`, `testATripIsPaidForFromFirstPurchaseUntilAfterIt`; checked in every random household.
- **Leftover and unmoved savings are a nudge, not a Wrap up question.** Moving adds them to this month's savings without changing spending money; the part covering this month's overspending keeps covering it; asked once. Tests: `testLastMonthsLeftoverIsANudgeNotAWrapUpQuestion`, `testUnmovedSavingsIsANudgeNotAWrapUpQuestion`, `testLastMonthsLeftoverCoversThisMonthsOverspendingFirst`; random households move or leave it.
