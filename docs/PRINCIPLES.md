# Budgeting principles behind Upside

Every money rule in Upside follows one of these widely used practices.
Before adding or changing a money feature, name the principle it serves
here; if none fits, stop and discuss before building. The rules themselves
are in `MONEY-MODEL.md`, each checked by a test listed in `LOGIC.md`.

| # | Principle | Where it comes from | What it means in Upside |
|---|---|---|---|
| 1 | **Pay yourself first** | Classic personal-finance advice (e.g. *The Richest Man in Babylon*; automatic savings in most guides) | Savings, card paydown, trips and goals come off the top of the plan before spending money. |
| 2 | **Give every dollar a job** (zero-based budgeting) | YNAB rule 1; zero-based budgeting | Income is split into bills, priorities and limits. Extra income and last month's leftover are offered a job (Needs attention), because unassigned money tends to get spent. |
| 3 | **Plan for irregular expenses with sinking funds** | YNAB rule 2 ("embrace your true expenses"); sinking funds in most budgeting methods; consumer-finance guidance on planning for irregular costs | Trips have their own fund; yearly or quarterly bills and big purchases are goals. Trip purchases draw down the trip fund, not savings. |
| 4 | **Earmark money for a purpose** | Mental accounting (Thaler); earmarking research (Soman & Cheema, 2011): labeled money is spent less | Money set aside is named (Savings, Trips, each goal), even when it sits in the same bank account. |
| 5 | **Roll with the punches** | YNAB rule 3 | Overspending gets exactly one source, chosen once: unassigned money, a priority, or next month (`MONEY-MODEL.md`). Overspending stays visible. |
| 6 | **Measure savings as income minus spending** | The standard savings-rate definition (personal saving = income − outlays) | "Saved" in a month = what came in − everything spent, trips included, wherever it sits. Moving money between your accounts is never spending or saving by itself. |
| 7 | **Check the balance of needs, wants and saving** | 50/30/20 (Warren & Tyagi, *All Your Worth*, 2005) | Where it goes shows needs, wants and saved against 50/30/20, as a guide, not a rule. |
| 8 | **Keep an emergency fund** | Common guidance: 3–6 months of essentials | The emergency-fund goal is sized from your essentials (bills + usual everyday spending). |
| 9 | **Spent money is spent** | Cash-basis bookkeeping | A category counts its limit or what's spent, whichever is more; lowering a limit never hides spending. |
| 10 | **Compare to your own history first** | Behavioral budgeting: personal baselines are more actionable than national averages | Usual amounts come from your last three months; published benchmarks (BLS) are shown only as context. |

## Measure vs. plan

Two different questions, kept apart:

- **Measure (what happened):** saved = income − spent (principle 6). Used by
  the recap, the year, cash flow and Where it goes.
- **Plan (what each dollar is for):** savings, trips and goals are separate,
  named amounts (principles 1–4). Trip purchases draw down the trip fund;
  money left over is offered a job.
