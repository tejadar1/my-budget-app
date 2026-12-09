# Upside release notes

Newest first. The top section goes into TestFlight's "What to Test" for each build.

## 0.45.1: Savings is one pot
- Saved = what came in minus what you spent. Money moved to savings and money left in checking both count. A trip paid from savings is spending, so savings goes down that month.
- Trips are paid from savings: the plan no longer has a separate Trips line. Your trip fund's monthly amount joins Savings, so spending money stays the same. Trips still stay out of everyday spending.
- Wrap up no longer asks what to do with last month's leftover, or about savings you didn't move: it's already saved.
- Cash flow, the recap, the year and Where it goes show "Saved" this way, with "Moved to savings & investing" listed on its own.

## 0.45: Year so far, cash flow and more
- Cash flow (Trends → Cash flow): where the money came from and where it went, for this month, last month or the year. Income on the left; each kind of spending, saving and what's left on the right. If more went out than came in, the gap shows as "From savings or cards".
- Bills has a calendar: each bill on its day, green once paid, blue still due. Tap a day to see its bills.
- Accounts shows net worth over time. Months Upside saw at the bank use that number; earlier ones are worked out from your transactions (so investment growth isn't in them).
- Notes on any purchase ("Mom's birthday dinner"). They show under the purchase, search finds them, and they're in the export.
- Settings → Export transactions: a spreadsheet (CSV) of every transaction, with categories, trips, owners and notes. It goes only where you send it.
- The year so far (Trends → the year) opens with a ring of where the money went: the total in the middle, each category as a slice, trips as one slice, and the small ones folded into "Everything else". Below it, the top four with amounts and share, "Show all" for the rest, and a summary: the dates covered, how many purchases and how many categories.

## 0.44.2: Settle up
- Wrap up settles overspending in one step: if savings, goals, trips or card paydown paid for last month's overspending, it shows how much of each and offers to make it all up this month (from this month's spending money), or let it go.
- Plan says when a limit is below what's already spent this month ("$X over in December: it's already spent, so it's still counted").
- Fixed: moving delivery out of Dining also splits this month's plan, last month's plan and past recaps, so delivery isn't counted twice anywhere. Phones that already ran 0.44.1 finish the split on first launch.
- Savings tells the truth after covering overspending: it shows what you saved against what you planned (say "$250 of $1,000"), with the part that paid for overspending in orange, instead of against the lowered target. At Wrap up, Upside offers to make that up next month (from next month's spending money, since it was spent).

## 0.44.1: Ordering In
- New category: Ordering In. DoorDash, Uber Eats, Grubhub, Seamless and other delivery apps go there instead of Dining. Past orders move over once, and if Dining had a limit, it's split so the two add up to what Dining had. Uber rides stay in Commuting. Trends counts ordering in as food eaten out.

## 0.44: Is this a bill?
- "It's a bill or subscription" is back on every purchase's page, as a tap: pick the Bills category, and Upside offers to file the store's other charges too.
- Needs attention asks "Is this a bill?" about charges that look like one but Upside couldn't be sure of: about monthly from the same payee at a regular time with amounts that vary (a utility filed under Home, rent by Zelle). Pick its Bills category, or say it isn't.
- Bills every 3, 6 or 12 months at about the same amount (a quarterly water bill, a yearly premium) are offered money set aside each month, so they're ready when they come.
- A reworded bill is matched only at about its usual amount, so a different charge from the same company (a yearly premium next to a monthly policy) is still held for.

## 0.43.2: One bill, one hold
- Fixed: a bill whose bank wording changed from one month to the next was held twice: once as the bill and again as "something else usually here", so a mortgage category could hold about a third more than the mortgage. It's one bill now, and its usual counts every month. That also shrinks Plan's "doesn't fit" gap by the same amount.

## 0.43.1: Fixes
- Fixed: stopping one of a store's subscriptions (say iCloud, when Apple also bills Apple One) could take both out of Subscriptions' usual on some screens. Only the stopped one leaves now.

## 0.43: A simpler Plan
- Plan is simpler. Your limits are yours: no more "usual → suggested" arrows, "a big cut" warnings or "Start from what you usually spend".
- When limits come to more than you have, Plan says why in one place: a bills category holding more than usual this month (for example "Rent / Mortgage: $X this month, usually $Y", tap to see what's counted and fix it). One button, Fit my limits, trims your own limits to fit, dining and shopping first, and says if anything's still left over.

## 0.42: Where it goes
- Trends › Where it goes: last month as shares of take-home pay. Needs · wants · saved against the 50/30/20 guide; food eaten out vs groceries with the typical share (about 38%, New York area and US); and each everyday category against its usual share. Each category's page shows its share too, and whether it counts as a need or a want (tap to change).
- Wrap up asks about the cause, not just the bill: a category over its limit 2–3 months in a row ("Dining went over 3 months in a row: about $520 a month against $400"). When the budget's tight it recommends bringing it back down, with a weekly amount to aim for, or easing down halfway first; raising the limit is offered only when there's room.
- A stopped bill now leaves its category's usual everywhere at once: Plan, the Budget card, Bills, suggested limits and the emergency-fund estimate all agree.
- Fixed: a stopped bill kept being held in its category when it had been stopped while sorted somewhere else (a loan stopped as "Loans" whose payments are in Car payment). It's found by its payments now, at any price and under any wording from the same company (the bank's "… AUTO PMT" for the lender), unless another running bill in that category is from the same company. A category's page lists its stopped bills and how much each was taking out of the usual.

## 0.41: Pay it back
- Overspending gets paid back: when a month ends over, Wrap up offers to pay it back from the next month, so overspending can't pile up on cards or out of savings. A big one can be spread out ("$146 a month for 3 months") so one bad month doesn't leave the next with nothing. The Budget card shows "Paying back November · 1 of 3".
- Wrap up says where overspending likely came from: if your cards grew that month, it most likely went on a card, and paying it back keeps it from becoming debt.
- Fixed: Wrap up offered last month's leftover for savings even when this month was already over. Now the leftover counts toward this month first (so "$579 over" becomes "$438 over" with $141 left from October), and only what's free after that can go to savings or cards. It also shows the math: what there was to spend and what was spent.

## 0.40: Bigger text
- At the largest Text Sizes, names and amounts stack, so an amount is never broken across lines; long names wrap instead of being cut off; a category's numbers go two by two.
- VoiceOver reads amounts with what they belong to, and Start the Month's steps as "Step 1".
- Savings' small buttons are full-size to tap.

## 0.39: Tap or swipe, and see your pace
- Includes 0.37 and 0.38, which didn't reach TestFlight: pace lines on the Budget card and each category, savings by month, a simpler Over the plan, Undo, and one Saving & trips section (details below).
- Easier to read: green, orange and red text and the account cards are a touch darker, so every word meets Apple's contrast minimum.
- Reduce Motion is respected: with it on, cards and banners fade instead of sliding.
- Bank logos on accounts: each bank's own icon, from its own website, kept on your phone (no logo service learns which banks you use). Banks without one get a letter on their color.
- Nothing is hidden behind a long-press any more. Everything is a tap or a swipe:
  - Goals: Add an extra $100, Bill paid start over, and Delete are on the goal's page.
  - Transactions: swipe left for Business or Transfer; tap a purchase to move it.
  - Categories: tap one, then Adjust limit. Needs attention: the ✕ hides.
- Things that look tappable now open: an income source (its paychecks, whose it is, Still paying, Not income), a bill (its charges, usual amount, Paid this month, Stop), and Trips on the Budget card.

## 0.38: See your pace
- Budget card: a line of what you've spent so far this month against a dashed even pace to what there is to spend. Drag along it to read a day.
- Each category, this month: the same line against an even pace to its limit, with last month in gray. "Dining is ahead of last month" before it goes over.
- Savings: bars of what you saved each month for the last year, with your monthly plan as a dashed line; months that made it are full green.
- Behind the scenes: every chart is checked to end exactly where its card's number is, in every made-up household after every step.

## 0.37: A calmer start
- Simpler overspending: Over the plan offers savings, cards, trips or goals, nothing else, and nothing is taken on its own any more. Your last choice is offered first next time. Moving money between limits is in one place: open the category, Adjust limit.
- Undo: Paid, Paid for the month, Stop, Not a bill, Not income, Count as income, and the answers to Needs attention questions show "Undo" for a few seconds.
- Bills have two actions: swipe right Paid, swipe left Stop. "It's not a bill" is one of Stop's choices.
- Savings: card paydown is labeled as not savings.
- One place for saving: Budget's "Saving & trips" shows Savings (moved this month of what you planned), each goal, and Trips together, with one total a month at the top. Savings used to sit alone above Categories, apart from goals.
- Trips read the same with or without a trip fund: "$417 a month · on track", or how much a month short.
- Fixed: a finished month used today's trip fund, so changing the trip fund rewrote last month's numbers. It keeps the trips it had, like savings and cards.
- Behind the scenes: docs/LOGIC.md lists every money rule with the test that checks it; new checks that the past doesn't change, every one-tap change undoes exactly, the next month adds up, and a bank sync applied twice changes nothing; 12 end-to-end flows.
- Fixed: the month recap judged all spending, bills included, against everyday limits, so a month with rent could look far over (or a light one under). It now compares everyday spending in categories with a limit to those limits, and to their usual.
- Fixed: when choosing what gives used up all of a month's savings, the Savings card said "Nothing set aside yet. Pick an amount in Plan", as if you'd never set one. It says "$0 to save in November. You planned $700. All of it went to paying for overspending this month." When only part went, it says how much ("$700 every month, $400 less for overspending this month").
- Start the month in three steps: in the first days of a month, Needs attention offers "Start December": wrap up November, check the income to plan on, then your plan. Each step opens the screen that already does it and comes back; done steps get a check. "Done for now" leaves the rest in Plan.
- Calmer Budget: Needs attention shows the three most important things, with "Show 4 more" for the rest.
- One vocabulary: "to spend" and "spending money", "left to spend", "limit", "not in a limit", "set aside", "held" mean one thing each, everywhere.
- Fixed: the month recap showed "safe to spend", worked out its own way, which could differ from the Budget card's "left to spend". It shows the Budget card's number now.

## 0.36.5: One charge, once
- New subscriptions and price increases ask once, in Needs attention: "New: Peacock, $7.99 a month since August. Keep it?" or "Netflix went up $2.50. Now $17.99 a month. Keep it?" Keep it, I'm cancelling it (it stops counting after this month), or Not a subscription. A later increase asks again.
- Income: swipe left on a source that isn't income (a friend paying you back) and tap Not income. Its deposits leave income and wait in Check these to be sorted, and Upside forgets that they're income.
- Tap any bills category (Bills & subscriptions › Counted in your plan) to see what it counts before saying it's all paid: the bills Upside knows with what each paid or is due (and what it usually is), other charges this month, and why anything is held ("These bills usually come to $830 of your usual $967 here, so $137 is held for anything else"). All paid for the month is at the bottom.
- Fixed: a pending charge stayed next to its final charge when the bank named it "pending" without flagging it (an "Uber Pending Transaction" for $132.97 beside the $138.91 ride with the tip), or when it was older than the two weeks each sync re-reads. It counted twice, and in Commuting even though the ride was Business. A pending charge now goes once its final charge arrives (same account and company, within ten days, within 30% for a tip), however old; one the bank never finished goes after three weeks.

## 0.36.4: Room that's really spare
- Bills that go up and down (utilities, phone) are recognized as the same bill whatever they come to. Once the usual ones have come this month, even for less than usual, nothing more is held for that category. Before, Utilities could keep holding $300+ after every bill was paid, because its three-month average was higher.
- Tap a bills category that's still holding money (Bills & subscriptions › Counted in your plan) to see why (which bills are still to come, or "usually $967 a month") and All paid for the month. Swipe left does the same. The money goes back into your spending money (Plan offers to save it; month end asks what to do with what's left).
- "Lower limits with room left" only takes what's truly spare: each category keeps enough for the rest of the month at its usual pace. Before, it took everything unspent, so mid-month Gifts could drop to $0 and Commuting to $10, and the next purchase there was over. On the 20th, a $300 Gifts limit that usually sees $150 offers $250, not $300; on the last day of the month, all of it.

## 0.36.3: Every number agrees
- Fixed (found by the new checks): a refund in a category with nothing bought yet that month showed the category at $0 but still took the refund off the month's total, so categories didn't add up to Spent. Totals now add up category by category.
- Fixed: a category whose limit was lowered to $0 this month said "Skipping this month" even after you spent there. It says "$X over $0 limit" now, like any category over its limit.
- Fixed: categories with no bar (no limit, or skipping) sat indented, out of line with the rest.
- Fixed: a bill paid under a different name than last month ("VEOLIA NJ PMT", then "VEOLIA WATER NEW YORK INC"), or through bill pay, stayed "Still due" and kept being counted. A bill now counts as paid when this month has a charge from the same company, or one in its category for about its amount. Paid somewhere Upside can't see? Swipe right on it: Paid. Its money is free again.
- Fixed: Plan worked out "to spend" again from whole-dollar sliders, so it could disagree with Budget by a few dollars (or by a trip fund that starts later) with nothing changed. Plan now starts from Budget's exact number and adds only what you change.
- Fixed: setting a limit to $0 "from now on" in Adjust limit removed the limit instead, so the category counted its usual and the month no longer fit. $0 is a $0 limit now.
- Fixed: a category with no limit that went past its usual (or a $0 limit with spending) showed a gray "$45 spent" in Categories while Over the plan called it over. It now says "$20 over its usual $25", the same as everywhere else.
- Behind the scenes: 200 made-up households, each put through 25 random everyday actions (choosing what gives, undo, adjusting limits, stopping bills, syncing, the other phone), checked after every step that every screen agrees and the month adds up.

## 0.36.2: Paychecks stay put
- Trips are one card on Budget, like a goal: the fund, the next trip with its progress, and whether you're on track ("$1,556 a month short" or "on track", "+2 more trips"). Tap it for every trip, the fund, and Add a trip.
- Fixed: a trip said "$1,856/month more to cover it", but that was the whole monthly amount, not on top of what the trip fund already adds. It's now what's needed on top, and trips share the fund: money promised to an earlier trip isn't counted again for a later one.
- Fixed: a deposit you mark "not spending" yourself is never turned back into income by a sync.
- An emergency fund with nothing in it yet no longer says "covers 0.0 months".
- New: an Income screen (tap Income on Budget, or Budget › More › Income). What's come in this month, each paycheck and what it adds to a usual month, when each last paid, the last six months, and "Deposits not counted": deposits of $100 or more marked as a transfer or sorted elsewhere, each with Count as income. A paycheck that went quiet can be kept with Still paying.
- Fixed: a paycheck could show as "stopped" (and drop out of your usual income) because its recent checks had been mistaken for transfers. Those checks come back now, and a payer who has paid this month is never called stopped.
- Fixed: when both phones changed the same purchase, one phone's copy replaced the other's whole. Since each phone syncs with the bank on its own (refreshing pending items, re-checking transfers), that could wipe out a "business" mark or an "Income" sort made on the other phone. The two copies now merge field by field, for purchases, accounts, categories, trips and rules, so both changes survive.
- Fixed: a sync could turn a paycheck into a "transfer" (when the same amount moved between accounts within a few days), so it vanished from income and the month looked overspent. Money sorted as income is never matched as a transfer now, and paychecks marked that way before come back on the next sync.
- Fixed: a pending item the bank later replaced (often with the posted one, under a new ID) stayed too, counting twice. It's removed once the bank stops sending it.
- Fixed: a deposit you'd said isn't a reimbursement was marked as one again on every sync.
- Overspending is only paid for on its own after a full sync with every bank answering, never partway through; and what it took is given back on its own when it turns out not to be needed (a late paycheck, a refund).

## 0.36.1: Choose once
- Fixed: Plan could say "Limits are $33 more than you have" while Choose what gives had nothing to choose. A limit lowered to $0 (by choosing what gives) counted as $0 there but as the category's usual in Plan and on Budget. It's $0 everywhere now.
- Over the plan lists one line per choice: "You paid $716 less on cards this month" instead of a new line each time you chose cards again, and lowered limits say which ones ("Groceries & Liquor −$190 · Gas & Auto −$150"). Undo puts back all of that choice.
- Choose once a month: after you pick savings, cards, trips or goals, more overspending that month comes out of the same place on its own, instead of asking again for every $40. Budget says so ("$40 more overspending came out of cards"), and Over the plan shows it. If it runs out, you're asked again. Undo stops it. Lowering other limits is never automatic.

## 0.36: Stop a bill
- A bill that's ending (cancelled, paid off, the last daycare month) can be stopped: Bills & subscriptions › swipe left › Stop, or long-press it. If it hasn't charged yet this month, choose "It already stopped" or "After this month's payment".
- Its money is spending money again right away. Before, a stopped bill kept being planned for about three months, until its average caught up.
- Ending later? "Pick the last month…" (a loan paid off in March, daycare through June). It counts through that month, and the bill shows "Last payment in March".
- Stopped bills are listed at the bottom of Bills with Restart. If one charges again, it comes back on its own.
- A regular bill with no charge for six weeks shows in Needs attention: "No Netflix charge since Sep 1. Did it end?" It ended: stopped, money freed. Not yet: it stays, and asks again next month if it still hasn't come.

## 0.35: How Upside works
- One page explains how Upside thinks: your month, planning, going over, income, sorting, Zelle and Venmo, transfers, trips and goals, savings, month end, alerts and your data. Settings › How Upside works, or Learn more wherever a screen used to explain itself.
- Screens are quieter: explanations moved to the page, leaving short facts ("$14,540 in so far", "Limits $4,400 of $4,464", "Only November changes").
- Over the plan: the amount to cover now matches the amount over ($4.30 over asks for $4, not $5), and lowering limits says the $10s it really lowers.

## 0.34.9: Pay changes
- When a paycheck comes in lower (a bigger 401(k) contribution, fewer hours), Budget asks after the first one: "Ron's paycheck went down $500. Plan on $X a month, or was it a one-off?" After two in a row it says so. Before, the plan took about two months to notice.
- Plan on it, and what there is to spend comes down from this month on, including an income you typed into Plan. If your limits no longer fit, Budget says so and you choose what gives.
- Just this once: it won't ask about that check again; a later lower check asks again.
- Raises stay careful: the plan only counts on more once it keeps arriving.

## 0.34.8: Zelle by person
- Fixed: Bank of America's "Zelle Transfer to …" was counted as a transfer between your own accounts, so those payments weren't in your spending at all. A Zelle to or from another person now counts; a Zelle between the two of you is still a transfer (matched by first name).
- When a Zelle name only looks like one of you ("Ronda" vs "Ron"), Budget asks once: "Is Ronda Smith one of you?" Your answer sticks.
- Settings › People you pay: everyone Upside learned from your sorting (Marlene · Phone & Internet), who's one of you, and who pays you back. Change a category (their past payments move too) or swipe to Forget.
- Once, after updating: Zelles that were wrongly marked as transfers move to Check these so you can sort them. Money a person sent you (paid back for dinner?) shows there too: sort it into the category it pays back, or Income.
- Zelle, Venmo, Cash App and Apple Cash are sorted by who the money went to. Money a person sends you is remembered separately from money you send them: paying Marlene is always the phone, but what someone pays you back for varies. Sorting a Zelle to Maria as Kids teaches Upside "Maria is Kids", not "every Zelle is Kids". A Zelle to someone new lands in Check these so you can choose.
- They read better too: "Zelle · Maria Lopez" instead of "ZELLE PAYMENT TO MARIA LOPEZ CONF# T0QX8".
- A regular Zelle (the same person, about the same amount each month, like a sitter or a cleaner) can now show up with your bills.

## 0.34.7: Room from anywhere
- A category with less than $10 left says "Used up" in gray, instead of an orange "$1 left".
- Adjust limit: when other categories don't have enough room, it now also offers to put less toward savings, cards, trips or goals, right there ("Pay $100 less on cards a month", "Save $100 less this month"). No trip back to Plan. "From now on" changes the monthly amount; "Just this month" changes only this month. Goals only give for this month.

## 0.34.6: Steady
- Fixed: Adjust limit on a category's screen closed by itself the first time you opened it.
- Built on Apple's newer Mac build machines with the iOS 26.5 SDK; builds will move to the iOS 27 SDK on their own once it's available there.

## 0.34.5: Smoother
- Sort categories: the ↑↓ button next to Categories on Budget sorts by Closest to the limit (the usual order), Most left, Most spent, or Name. Remembered on this phone.
- Category names are never cut short: the amount sits under the name.
- Long-press a category on Budget: Adjust limit, See purchases, or Trends.
- Fix a purchase in place: in a category's purchases, swipe left for Move or Business, or long-press to move it straight to another category. Handy for the odd charge that landed in the wrong place and inflates your usual.
- Pull down on Budget to sync your banks, as on Accounts.
- Plan tucks away categories you never use (no limit, no usual, nothing spent) behind "Show unused".
- Budget's card adds how fast you've been spending: "So far you've spent about $40 a day, faster than that."
- Trends: the bars use the whole chart now; your income moved into words ("That's about 31% of what comes in").
- Light haptic taps when you save Plan, adjust a limit, choose what gives, hide a warning, sort, or move a purchase.

## 0.34.4: No more loop
- Fixed: Plan offered "Save the $X not in any limit" with money that was already covering a category that went over. Saving it left that category uncovered on Budget, which sent you back to Plan. Plan now counts spending past a limit the same way Budget does, so it only offers money nothing is using.
- Fixed the same mix-up on Budget's Details: "Not in any limit · put it toward savings" no longer offers money that's covering overspending.
- Fixed: Plan counted extra income (a bonus, a third paycheck) as spending money before you gave it a job; Budget didn't. Both now wait until you choose what it's for.
- Fixed: Credit cards said you were behind on paydown after you chose "Pay less on cards" this month. It now uses this month's amount.
- Fixed: last month's wrap-up was worked out with today's savings and card amounts and left out goals. Each month now keeps the savings, card paydown and goals it had.
- Lowering limits to pay for overspending no longer sets off "80% of your limit" alerts for those categories; only going past them does.
- Trips: a month you chose to put less toward trips isn't counted as overspent.
- Plan's limits note says how much spending past limits uses ("Spending past limits uses another $33").

## 0.34.3: Adjust a limit where you see it
- Tap a category, then Adjust limit, to change just that one. Pick From now on or Just this month.
- It checks right away whether it fits what you have. If raising it goes past that, it says by how much and offers to take it from categories with room left ("Take $100 from Shopping · $267 left"). Save waits until it fits. Lowering a limit is always fine.
- The category screen also shows the limit next to what's spent.
- Fixed: Plan said "Nothing is over its limit" when a category was over but money not in any limit covered it. It now says so.

## 0.34.2: Nothing left to do
- Plan no longer asks you to "Choose what gives" for overspending you've already paid for. It says "2 categories are over, and it's paid for: … Nothing else to do."
- "A big cut · Step down to it instead" shows only while planning the month, not on limits you lowered for this month only.

## 0.34.1: Clear about what to do
- When limits add up to more than you have, Plan says so once, in one sentence, with one button: "Choose what gives". Before, it only said it in red at the bottom, with nothing to press.
- Choose what gives now starts with lowering limits that still have room this month ("Shopping $300 → $200"), then the bottom of your plan: goals, trips, cards, savings. What went over stays over; your standing limits don't change.
- The same goes for Needs attention: "Limits are $2,769 more than you have" opens those choices instead of Plan.
- Quieter limit rows: what's spent and your usual in gray, and at most one short note ("November only", "Changed from $50") in gray instead of green. Suggested amounts show only while you're planning the month, where a button uses them.
- Overspending you've paid for leaves Needs attention: once you choose what gives, the row goes. The category still shows over in Categories, and the recap names it. What's left of the gap, if anything, shows as "Limits are $X more than you have".
- Hide a warning: over, on pace, or limits past what you have. Tap the ✕ (or long-press, Hide until it changes). It stays hidden this month unless the amount grows.
- Fixed: a small limit stepping down (Gifts $30 → $20) said "about 60 months" and never moved. Each step is now at least $10.

## 0.34: Overspending, called out
- Going over a limit is called out instead of covered. Needs attention says "Dining & Bars is $100 over" and what it costs: "Comes out of cards or savings unless you spend less elsewhere". The category stays over all month; its limit isn't raised to hide it.
- Tap it to see what drove it (purchases, the biggest one) and choose what gives, starting from the bottom of your plan: put less toward goals, trips, pay less on cards, or save less, for this month only. Savings comes last and is never chosen for you. Or spend less elsewhere: it shows which categories have room, and nothing changes.
- Money not in any limit pays first, and it says so: "$100 less left at month end".
- On pace: "Dining is on pace to go $80 over" after the first week, before it happens.
- Plan shows what this month gave up ("This month you paid $100 less on cards"). "Cover overspending" is gone.
- The month's recap names it: "To pay for it, you saved $100 less than planned."
- Business purchases are never overspending: you'll be paid back, so nothing has to give. Business charges carried on a card no longer count toward card paydown.

## 0.33: Trends and year in review
- Trends, under More: what you spent each month for the last year (with your income as a line), one sentence on how it's going ("About $4,300 a month lately, $210 less than the three months before"), what changed last month compared with usual, and every category's last six months side by side. Tap any category for its purchases.
- Year in review, under More ("2026 so far"; in January, last year "in review"): money in and out for the year, where it went with each category's share, your highest and lowest months, how many months stayed within the plan, who spent what, the biggest purchases, and fees for the year. If your bank history starts mid-year, it says so.
- Trips stay out of the month-to-month comparisons, so a vacation doesn't look like a trend; the year counts them separately.
- Recap: when the month came in under the plan overall, it no longer says the month went past the plan; it says which category went past its own ("One category went past its plan: Entertainment (+$74).").

## 0.32.3: Plan the way you budget
- Plan works the way you budget: you set the limits; during the month you only cover overspending.
- While planning the month (from the wrap-up, the first days of the month, or before anything's spent): "Start from what you usually spend" fills the limits, fit to what you have.
- Once the month is underway, the one button is "Cover overspending", shown only when a category is over. It raises each one for this month only, from money not in a limit and then from categories with room left, and lists exactly what moved. Nothing else changes: not your other limits, not savings, cards or trips. Pressing it again does nothing.
- If there isn't room to cover it all, it says how far the month is past the plan instead of trimming things you chose.
- The month's recap starts with where it went off plan, compared with the plan you started the month with: "October went $490 past the plan. Most of it: Dining & Bars (+$310) and Shopping (+$180)." Each line says what drove it: "Planned $500 · spent $810 · 14 purchases, biggest $95 at Nobu". Categories under plan are listed as "Went well".
- Gone: "Make limits fit" and "Rebalance the rest of the month", which recalculated every limit.

## 0.32.2: Better guesses
- Better guesses for stores Upside doesn't know (your Robinhood card sends no categories). It reads the name: "Frankies Dogs" → Dining, "Etix Ticket" → Entertainment, "Zeffy" → Gifts, plus words from stores you've already sorted. Old "Shopping?" guesses get another look.
- When there's truly nothing to go on, Check these asks "Choose a category" instead of guessing Shopping.

## 0.32.1: Clearer Plan buttons
- Plan has fewer, clearer buttons. At the top, only when something doesn't fit, one sentence and one button: "Make it fit" when the plan is more than your income, or "Put $X less toward trips" when you usually spend more than you have.
- Everyday limits has one big button that says what it will do: "Make limits fit" (trims limits, then trips and card paydown), "Rebalance the rest of November", or "Use recommended limits".
- You see where you ended up right under the button you pressed: "Fits: limits $3,950 of $3,992 to spend" (or how much is still short), what changed, and Undo.
- No button lowers savings anymore; only its own slider does.
- Money no limit uses: one "Save the $X not in any limit" button at the end of the limits.

## 0.32: Save first, plan realistically
- Extra income waits for a job. A bonus, overtime or a third paycheck no longer turns into spending money on its own. Needs attention says "$1,700 more came in than planned", and saving it is the first choice; you can also put it toward cards or add it to spending money.
- Payday reminder: when a paycheck lands and this month's savings aren't done, you get "Payday: move $750 to savings", that paycheck's share. Turn it off in Settings › Alerts.
- Savings is protected. Fix it for me trims trips and card paydown but no longer cuts savings; if that isn't enough, it says how much is still short.
- Plan vs. what you usually spend: when your usual everyday spending is more than you have to spend, Plan says by how much and offers to put less toward trips.
- Step down to a goal. A limit far under what you usually spend ("Usual $3,099: a big cut") can step down instead: it starts 10% under your usual and drops 10% each month you stay within it, until it reaches your goal. A month over repeats the step.
- Clearer labels in Plan: "This month only" for covers and money already spent; "changed from here on" for changes that carry into next month.
- Rebalance is a big green button.
- Last month's plan is kept when this month's starts, so last month's extra savings, covers and leftovers still add up in its recap and wrap-up.

## 0.31: Plan, adjust, look back
- Plan the month at the start: the month-end wrap-up now ends with "Plan November". That save is the month's plan. Without it, changes on the 1st–5th still count as planning.
- After that, changes are adjustments. Plan says so at the top, and "Use recommended limits" becomes "Rebalance the rest of November": it covers what's already spent and fits the rest to what's left.
- When two or more categories are over, Needs attention shows one row ("4 categories are $768 over") that opens Plan already rebalanced. Review it, then Save. One category over still offers Cover.
- Adjusted limits in Plan show what the plan had: "Planned $0 · adjusted for this month".
- The month's recap shows planned, adjusted and spent for each category over the plan, and lists spending the plan had no limit for, with a suggested limit.
- Recommended limits cover what's already spent: a category is never set below the money already gone this month, and only the room above that is trimmed. Plan shows "$490 spent so far → $490" for these.
- Those raises are for this month only. Next month the category goes back to its usual limit (or none).
- Month end judges against your original plan. The first time you change the plan after spending starts, the app keeps a copy of the plan as it stood; the monthly recap compares spending with that copy ("over plan"), so mid-month adjustments don't erase what went differently. Your changes still carry into next month.

## 0.30.1: Plan on a typical paycheck
- Usual income now plans on a typical paycheck from the last 6 months, leaning low, instead of the average. Overtime, bonuses and the higher fall paychecks after Social Security stops being withheld no longer raise the plan; when they come, they show up as money left over at month end.

## 0.30: A simpler Budget page
- Budget reads top to bottom: how much you can spend, what needs you, savings, categories, goals and trips, then More.
- Needs attention: one list, shown only when something needs you, with a row each for a bank that isn't syncing, a category over its limit, last month's wrap-up, purchases to check, and limits that don't fit. Each row opens a screen that explains it.
- Last month's wrap-up is now step by step, with the facts first: "You planned to save $1,500 and $502 went in. The other $998 should still be in checking." Then a clear choice: save it this month, or skip it. This replaces Catch up and Let it go.
- Cover opens its own screen: how much over, and which categories have room to cover it, for this month only (rounded up to the dollar).
- Categories are one list with a thin bar each, closest to its limit first, then Show all. The tiles and the By category totals are gone.
- Savings is one row with a bar; tap it for the details and What counted.
- Goals and trips share one section with a single Add button.
- More: Bills, Credit cards, Fees & fines, Business and the monthly recap in one Settings-style list.
- The Budget card no longer has an Adjust plan button; Plan is in the toolbar.
- Plan warns when savings, card paydown and trips don't fit in your income after bills: a red section with ways to lower them, and Save asks before keeping a plan that spends more than you make. The Budget card says so too.
- Plan's bar counts last month's money put to work this month (a catch-up or leftover), so it no longer shows a false "more than your income".

## 0.29.1: Month-end check-in
- A yearly or quarterly bill goal can name its bill category. The plan then stops holding back that bill's usual every month, and the month it's paid comes from the goal, not that month's money.
- Accounts a goal or the trip fund follows aren't counted as regular savings, so the same dollars don't count twice.
- Card paydown uses the balance you carry (what's owed minus this month's new charges) for "clear in about N months".
- The check-in also tells you when last month's everyday spending went over the plan.
- Month-end check-in: early each month, Budget shows what last month's plan said versus what happened. Savings not moved or card paydown not paid can be caught up this month (without cutting this month's spending money) or let go; unspent money gets Savings, Cards or Keep.
- Card paydown on the Budget card shows progress ("$344 of $1,301 paid down") and, in the last 10 days, how much is left to pay.
- Trip fund can be kept in a real savings account (Trip fund → Kept in). Its balance becomes the fund, and that money doesn't count as regular savings.
- Savings: buying or selling stock inside Robinhood (or any brokerage) no longer counts against what you saved; only money taken out of the account does.

## 0.29: Savings you can check
- Savings card: "What counted" lists the transfers behind "saved so far", so you can see where a number like $2 came from.
- Money arriving in a savings or investment account counts toward savings even when Upside can't match it to the transfer out (brokerage deposits often don't match). Interest, dividends and sales don't count.
- Saved & invested: open a transfer (or long-press it in Transactions) and turn on Saved & invested for money moved to investing, like Robinhood. It counts toward your savings, and future transfers worded the same way follow.

## 0.28, November 8 (sharing fixes)
- Share budget opens Apple's sharing screen reliably (it could fail silently with Face ID lock on), shows a spinner while it prepares, and explains any problem.
- Large-purchase alerts and bill detection look at whole purchases, so a split purchase isn't counted twice.
- With trips turned off, purchases no longer show a Trip picker.
- Leaving a shared budget, or the owner stopping sharing, keeps that phone's copy as its own budget (and says so) instead of bringing back old data.
- Settings: removed the old "Share with your partner · Coming soon" row; sharing lives in Settings → iCloud.

## 0.28, November 8 (iCloud, goals, splits)
- Sharing is private to the person you invite. Settings → iCloud lists who has access (joined or invited), Upside notifies you when someone joins, and warns if more than one person has access.
- Goals you track by hand fill up each month by what the plan set aside for them.
- Split a purchase: open it and tap "Split this purchase…" to divide it by category (groceries and home) or between the two of you (Half each). Each part counts in its own category and for its own person.
- Goals: add an emergency fund (with months of essentials covered), a yearly or quarterly bill (set aside monthly until it's due), or a big purchase. Each takes its monthly amount off the top in your plan. Long-press a goal to add to it, mark a bill paid, or delete it.
- Trips can be turned off: Settings → Plan for trips.
- Rollover: turn on "Roll over what's left" for a category (Settings → Categories) and unspent money adds to next month's limit.
- Early each month, Budget asks what to do with last month's unspent money: Savings, Cards or Keep.
- New alerts: bills due in two days (9am), checking running low (under your amount or under bills still due), and purchases over your amount. Each can be turned off in Settings.
- iCloud: your whole budget backs up to your private iCloud automatically and comes back on a new phone or after reinstalling.
- Share your budget: Settings → iCloud → Share budget sends an iCloud invite. Once accepted, both phones read and edit the same budget; changes from both are combined, not overwritten.
- Only your phone talks to the banks; the shared budget carries the results. The SimpleFIN key never goes to iCloud.
- Settings shows iCloud status ("Backed up 2 min ago") or what's wrong, with the reason.

## 0.28, November 7 (Plan and covers, fines)
- Tickets and fines go in Minimize with fees (aim for $0); a Tickets category you made moves there once. Any category's detail in Settings → Categories now has a Group picker: Everyday, Bills or Minimize. The tile is now "Fees & fines".
- Plan shows this month's limits including anything you covered, marked "Adjusted for this month". Saving the plan keeps those covers; a limit you change in Plan becomes your usual limit.

## 0.28, November 5 (SimpleFIN in the app)
- Cards: "Balance up since…" can no longer be more than what's owed, and needs a few months of card history first.
- Recap hides "Usual income" when it matches income. Trips say "On the trip" instead of "During and after".
- The bank warning only watches everyday accounts; mortgages and investments update less often.
- Manage banks without leaving Upside: Settings → Manage banks (and Fix in SimpleFIN on the bank warning) opens SimpleFIN Bridge inside the app. Add a bank, sign in again or tap Adjust; Upside syncs when you close it.

## 0.28, November 4 (cover overspending)
- Over this month: categories past their limit show on Budget with Cover. Pick another category with room (or money not in a limit) and it moves for this month only, so overspending doesn't quietly eat into savings.
- Savings card says "$X saved of $Y", what counts as saved, and how much is left to move this month.
- Accounts warns when a bank stops sending new activity (3+ days) or SimpleFIN reports a connection problem, with a link to SimpleFIN Bridge to fix it. Each account shows when the bank last updated it.
- Income: paychecks into a bank that only shared a few weeks of history now count. Upside estimates the usual month from the paychecks it can see (two checks two weeks apart = two a month) and marks them "estimated from recent pay".

## 0.28, November 4 (simpler Budget and Plan)
- Budget card leads with one number and bar; tap Details for income, bills, savings and trips.
- Savings is one number, set in Plan; the Savings card shows how much has moved toward it.
- Plan shows where your income goes as one bar, with sliders for savings, card paydown and trips, and what each means (a year of savings, months to clear cards).
- Plan: "Use my usual income" switch, and an "Extra just this month" amount (replaces the separate Save money screen).
- Limits change only in Plan; Categories in Settings shows how each was set.
- First run shows only the names card and setup steps; Fees and Trips appear once there's data.

## 0.28, November 4 (Apple polish)
- Store names read cleanly: "SQ *BLUE BOTTLE #12" shows as "Blue Bottle". The bank's text is still on the purchase screen.
- Purchases show a category icon, with a small dot for whose account it was.
- Spending shows without a minus sign; money in shows with a plus, like Apple Card.
- Big numbers grow with your iPhone's Text Size setting.
- Shorter explanations under each section.
- Same words everywhere: "left to pay" for bills, "Categories & limits" in Settings.
- Hide account is no longer red, since you can undo it. Month arrows are easier to tap.
- Business shows a clear empty screen when there's nothing yet.
- First run asks for your names, then shows the setup steps; the plan appears once there's data.
- New categories are suggested after 3 purchases, not 1.

## 0.28, November 3 (afternoon)
- Subscriptions: a store that bills several things is checked one price at a time, so iCloud and Apple One are both found, and Tesla Connectivity is found apart from charging (which stays in Gas & Auto).
- More subscription names recognized, like Apple Services and Tesla subscriptions.

## 0.28, November 3 (morning)
- Plan: when recommended limits still don't fit, it shows how much you're short and how to close it: pay less on cards, put less toward trips, save less, or cut limits deeper this month.
- Fix it for me: one button that closes the gap for you. It trims flexible limits a bit more, then takes from trips, then card paydown, and savings last, and says what it changed.

## 0.28, November 3 (late)
- Not a bill: the store's purchases move to an everyday category (check it in Check these), so the bills total drops and they count against your limits. They stay out of Bills after syncs.
- It's a bill: long-press any purchase in Transactions to file it under a bill category.
- Bills & subscriptions tucks the stores you removed into a collapsed "Not bills" list.
- Income to plan for is used as you enter it, even above your usual (your usual can be low when a bank only shares a few weeks). Plan says how far above usual you are.
- Plan lists each paycheck in the income pot, with whose it is (tap to change) and what it adds to a normal month. Pay that stops for 5 weeks stops counting toward your usual.

## 0.28, November 3 (evening)
- Plan counts a normal two-paycheck month as your usual income. A third paycheck shows up as a bonus when it lands.
- Planned income above your usual only counts once it arrives. Until then the plan uses your usual.
- Recommended limits cut at most 25% below usual in a month. If that isn't enough, the plan shows how far over you are.
- Bills: the big number is everything left to pay this month (it matches the plan), with what's paid so far beside it.
- Check these: each purchase shows its guessed category as a button. Tap Right to agree, or tap the category to change it.
- Groceries is now Groceries & Liquor, and liquor and wine shops (Total Wine, Astor Wines, Drizly…) go there. Wine bars stay in Dining & Bars.
- New standard categories: Home & Repairs (contractors, Home Depot, cleaning, furniture), Fitness (gyms, classes, Peloton), and Pets, split from Kids.
- Rent / Mortgage also catches co-op and condo common charges and HOA fees.
- Savings shows where its amount comes from: every month (set in Plan) and any extra just this month, which you can remove in Plan.
- Savings card figures are clearer: moved to savings so far, usually moved, extra paid on cards.
- Accounts: long-press a card to hide it. Accounts at $0 with no activity in 90 days move to an "Empty accounts" group at the bottom.

## 0.28, November 2 (cards in the plan, not a bill)

- Credit cards live in one place: the Card paydown line in the month plan. Tap it for what's owed, this month's payments against your target, and each card.
- Bills & subscriptions: swipe left on anything that isn't one ("Not a bill" / "Not a subscription"); hidden ones can be shown again.
- The Adjust plan button is shorter.
- Lowering limits frees money: Plan shows what's unassigned and adds it to savings or card paydown in one tap; the month card shows "Not in any limit".
- Categories without a limit count their usual spending, so "unassigned" money is real money.

## 0.28, November 2 (one Plan screen)

- One Plan screen (Budget > Plan, or Adjust plan on the month card): savings, card paydown and trips each month, then recommended everyday limits that fit what's left.
- Recommended limits update as you change savings, cards or trips; "Use recommended limits" applies them.
- Income to plan for: set the income you plan around. If more comes in, the extra counts; finished months use what really arrived.

Try: Budget > Plan, raise savings, and watch the recommended limits.

## 0.28, November 2 (business expenses)

- Mark a purchase as a business expense (purchase sheet, or long-press in Transactions). It stays out of your budget.
- Reimbursements (Expensify, Concur, Navan, "reimbursement") are recognized and don't count as income.
- Budget shows what you're still owed; tap it for business purchases and what's been paid back. Transactions has a Business filter.

## 0.28, November 2 (pay yourself first)

- Pay yourself first: set savings and card paydown each month (with a suggestion to clear your cards in 6 or 12 months). They come off the top with trips and bills.
- Everyday limits fit what's left: they start from your usual, then shopping, dining and other flexible spending is trimmed until everything fits.
- Recalculate in Limits now fits your plan instead of copying your averages.
- The credit card check lives on Budget only (next to card paydown); Accounts shows balances.

Try: Budget > Savings > Pay yourself first.

## 0.28, November 2 (subscriptions)

- Upside finds subscriptions on its own: the same price around the same day every month. Found ones show in Check these.
- About 60 more subscription services recognized by name.
- On a category page, tap a month in the chart (or the list under it) to see that month's purchases.

## 0.28, November 2 (savings and subtotals)

- Savings card right under the plan: this month's goal, what's actually been saved or invested, and whether spending leaves room for it.
- "By category" subtotals: everyday against its limits, bills against what's expected, fees, and trips.
- Category sections show what's been spent in each.

## 0.28, November 2 (bills)

- Bills in the plan count at least each bill category's usual amount, so bills not paid yet are planned for.
- Tap Bills to see each category: paid so far, usual, and what's still to come.

## 0.28, November 2 (month plan)

- Budget now reads top-down: Income, minus Bills, Savings and Trips, leaves To spend.
- One number to watch: left to spend, with about how much a day.
- If your everyday limits add up to more than you have, Upside says so and trims them to fit.
- Tap Bills for what's paid and due, Savings to set or change your goal.
- Per-person amounts under the plan count everyday spending only, matching Spent; bills stay out of Top categories.

## 0.28, November 2 (Transactions tab)

- New Transactions tab: every purchase by month, with search by store or amount.
- Filter to All, To check or Transfers, and by category or person.
- Long-press to change a category, swipe right to confirm a guess, swipe left to mark a transfer.

Try: the Transactions tab, then long-press any purchase.

## 0.28, November 2 (income card wording)

- Safe to spend says when it's counting your usual income; "Left so far" counts only what's arrived.
- Check these: the "Sort all" question stays on screen until you answer.

## 0.28, November 2 (trip fund)

- Trip fund: set aside an amount each month; anything tagged to a trip comes out of it, and what's unused carries over.
- The Income card shows what's set aside for trips, and Left over is after it.
- Each upcoming trip says whether the fund covers it, or how much a month would.
- Safe to spend: the Income card shows what you can still spend and keep your savings and trip money, after bills still due.
- The trip fund only gets what a month actually had left; overspending means less for trips.
- Each trip is paid for evenly from its first purchase through the month after it, and Safe to spend keeps that amount each month.

Try: Budget > Trips > Start a trip fund.

## 0.28, November 2 (sorting and cards)

- Many more restaurants recognized (chains and words like pizzeria, taqueria, pho, halal, steakhouse).
- Parking, garages, tolls, bridges and car repair go to Gas & Auto.
- Purchases Upside guessed earlier are re-checked against the new lists.
- Credit card check (charged vs paid, growing balances) is on the Budget page too.
- Re-sort moved to a "Start over" section at the bottom of Settings and asks twice.

## 0.28, November 2 (savings bars)

- Save money: each bar shows what you keep in gray and what you save in green.

## 0.28, November 2 (income)

- Income now comes first on the Budget page: this month's paychecks, your usual, and what's left after spending.
- A paycheck that usually lands on the 1st but arrives a day or two early counts for the month it's for.
- Weekly and every-two-weeks pay: months with an extra paycheck say so, and your usual income doesn't jump.
- Education (tuition, school, daycare) is a bill: it shows with your bills and the savings plan never trims it.

Try: the Income card at the top of Budget.

## 0.28, November 2 (morning)

- Every purchase is sorted automatically. "Check these" lists the few Upside guessed: tap ✓ or fix it once.
- Savings sits in the This month card. The plan shows the limit to stay under in each category; +$50, +$100 or "Most I can" trims more.
- Maximize and Minimize: saved & invested (savings, 529, Vanguard) next to fees & interest (card, plan and bank fees).
- New categories: Commuting & Rides (subway, LIRR, taxis, Uber), Car payment, Taxes. Rides moved out of Gas & Auto.
- Tap a limit to see the last 3 months behind it. "Recalculate" resets limits after you add a bank.
- Usual spending counts each bank only for the months it has history.
- Hide accounts you don't want in the budget.
- Over-limit bars keep each person's color, with the overspend in red.
- Settings switches are green.

Try: Check these on the Budget page, the savings line in This month, and Limits › tap a category.

## 0.28, November 1 (night)

- Golf shows up in Recommended categories.
- Dining & Bars is one category, with more bar names recognized.
- Uses the bank's merchant code (when sent) to sort unfamiliar stores.

## 0.28, November 1 (evening)

- Sorting one purchase offers to sort others with the same name.
- Usual income next to Income; the This month card always shows each person.
- Face ID lock covers open screens; Upside asks once for notification permission.
- All credit cards recognized; more card payments matched; recap can be swiped away.
- Lenny's-style regular spots no longer count as bills.
