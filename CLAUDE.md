# Upside (native iPhone app in `native/`)

## Before any change: impact first
Follow `docs/IMPACT.md` for every change. Before coding, list the shared
calculations the change touches (`scripts/impact-map.sh`) and every screen
that reads them; after, add tests proving those screens still agree, and
write an **Impact:** section in the commit message. Money rules live in
`docs/LOGIC.md`, each with the test that checks it. Overspending,
leftovers and month-end settling follow `docs/MONEY-MODEL.md`: change that
first, and reuse its steps instead of adding a new mechanism. Every money
rule must trace to a practice in `docs/PRINCIPLES.md`; name it in the commit.

## Workflow
- Ship to TestFlight only when the user says "Build": a commit whose
  SUBJECT ends with `[ship-native]` (never in the body).
- Nothing user-specific (names, amounts, banks) in code.
- No data sent to third-party services.
