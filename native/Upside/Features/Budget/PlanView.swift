import SwiftUI

/// The one place to plan the month: savings, card paydown and trips come
/// off the top, and everyday limits are recommended to fit what's left.
struct PlanView: View {
    enum Mode { case normal, planning }

    @Environment(BudgetStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// `.planning` from the month's wrap-up (this save makes the plan).
    var mode: Mode = .normal
    @State private var plannedIncome = 0
    @State private var savings = 0
    @State private var paydown = 0
    @State private var trips = 0
    /// This month's everyday limits in whole dollars, covered amounts
    /// included; 0 means no limit.
    @State private var limits: [String: Int] = [:]
    /// The limits as loaded, so Save only touches the ones you changed.
    @State private var loadedLimits: [String: Int] = [:]
    @State private var useUsual = true
    /// Extra savings just this month, in dollars.
    @State private var extra = 0
    @State private var confirmOver = false
    /// What "Fix it for me" did, shown until the next change.
    @State private var fixNote: String?
    /// Where the last fix was made (its result shows right there) and what
    /// to put back on Undo.
    @State private var fixAtTop = false
    @State private var undo: (limits: [String: Int], trips: Int, paydown: Int)?
    /// Limits a recommendation raised only to cover what's already spent:
    /// shown dollars → the standing limit to keep for next months.
    @State private var thisMonthOnly: [String: (shown: Int, standing: Cents?)] = [:]
    /// Categories to start stepping down on Save: id → goal (dollars).
    @State private var stepGoals: [String: Int] = [:]
    /// Categories to stop stepping down on Save.
    @State private var stopSteps: Set<String> = []
    /// What has to give, for limits past what there is (opened from Plan).
    @State private var showWhatGives = false
    /// A bills category opened from "Why it doesn't fit".
    @State private var checkingBills: BudgetStore.BillLine?
    /// Categories never used (no limit, no usual, nothing spent) stay tucked away.
    @State private var showUnused = false

    private var month: Date { store.currentMonth }

    /// Everything the screen shows, worked out once per redraw.
    private struct Numbers {
        var base: MonthPlan
        var usualIncome: Cents
        var income: Cents
        var extraSavings: Cents
        /// Last month's leftover put toward cards this month.
        var extraCards: Cents
        /// Money this month has besides income: last month's leftover given a
        /// job, rolled-over limits, bills paid from a goal's fund.
        var carried: Cents
        var tripCost: Cents
        var toSpend: Cents
        var recommended: [String: Cents]
        /// Limits plus usual spending for categories without one.
        var total: Cents
        var owed: Cents
        /// Limits, with what's spent counted where it's more than a limit.
        var committed: Cents = 0
        /// Limits use more than there is, by at least a dollar once rounded
        /// (cents left from rounding a choice aren't a problem to show).
        var short: Bool { committed - toSpend >= 50 }
        /// Overspending paid for this month, by what gave.
        var cuts: [PlanPriority: Cents]
        func cut(_ p: PlanPriority) -> Cents { cuts[p] ?? 0 }
    }

    /// The slider values as loaded, so Plan can start from Budget's exact
    /// numbers and only add what you change.
    private struct Loaded: Equatable {
        var savings = 0, paydown = 0, trips = 0, extra = 0, plannedIncome = 0
        var useUsual = true
    }
    @State private var loaded = Loaded()

    private func numbers() -> Numbers {
        let base = store.monthPlan(month)
        let usualIncome = store.averageIncome(before: month) ?? 0
        let cuts = Dictionary(grouping: store.overrunCuts(in: month), by: \.source).mapValues { $0.reduce(0) { $0 + $1.amount } }
        // Paid-for overspending lowers this month's amounts, not the sliders.
        let goals = max(0, store.goalsSetAside(in: month) - (cuts[.goals] ?? 0))
        // Leftover from last month given a job adds back what it takes off.
        let leftoverCards = store.plan.flatMap { store.isInMonth($0.month, month) ? $0.cardExtra : nil } ?? 0
        /// The month worked out from slider values (whole dollars).
        func work(_ v: Loaded) -> (income: Cents, savings: Cents, cards: Cents, trips: Cents, toSpend: Cents) {
            let planned = v.useUsual || v.plannedIncome == 0 ? nil : v.plannedIncome * 100
            // Same as Budget: extra income counts only once it has a job.
            let income = BudgetStore.incomeToSpend(expected: BudgetStore.incomeToPlanOn(planned: planned, usual: usualIncome),
                                                   received: base.incomeReceived,
                                                   used: store.plan(for: month)?.extraIncomeUsed ?? 0)
            // $0 for trips means each trip saves its own share.
            let tripCost = store.data.tripsOff == true ? 0 : v.trips > 0 ? v.trips * 100 : store.tripScheduleSetAside(in: month)
            let savings = max(0, v.savings * 100 + v.extra * 100 - (cuts[.savings] ?? 0))
            let cards = max(0, v.paydown * 100 + leftoverCards - (cuts[.cards] ?? 0))
            let trips = max(0, tripCost - (cuts[.trips] ?? 0))
            return (income, savings, cards, trips,
                    income + base.carriedIn - base.paidBack - base.bills + base.fundedByGoals - savings - cards - trips - goals + base.rolledIn)
        }
        let now = Loaded(savings: savings, paydown: paydown, trips: trips, extra: extra,
                         plannedIncome: plannedIncome, useUsual: useUsual)
        let edited = work(now), before = work(loaded)
        // Budget's exact number, plus only what you've changed here. Working it
        // out again from whole-dollar sliders could disagree with Budget by
        // cents, or by a trip fund that starts later, with nothing changed.
        let income = base.income + edited.income - before.income
        let extraSavings = extra * 100
        let tripCost = store.data.tripsOff == true ? 0 : trips > 0 ? trips * 100 : store.tripScheduleSetAside(in: month)
        let toSpend = base.toSpend + edited.toSpend - before.toSpend
        let total = limitsTotal(limits)
        // Same count as Budget: overspending uses money too.
        let committed = store.committedSpending(limits: setLimits(limits), in: month)
        return Numbers(base: base, usualIncome: usualIncome, income: income, extraSavings: extraSavings,
                       extraCards: leftoverCards, carried: base.carriedIn - base.paidBack + base.rolledIn + base.fundedByGoals,
                       tripCost: tripCost, toSpend: toSpend,
                       recommended: store.recommendedLimits(toSpend: toSpend), total: total, owed: store.cardsCarried,
                       committed: committed, cuts: cuts)
    }

    var body: some View {
        let n = numbers()
        NavigationStack {
            ScrollViewReader { proxy in
            Form {
                Section {
                    PlanSplit(parts: [
                        .init(name: "Bills", amount: n.base.bills - n.base.fundedByGoals, color: .gray),
                        .init(name: "Savings", amount: max(0, savings * 100 + n.extraSavings - n.cut(.savings)), color: Theme.accent),
                        .init(name: "Cards", amount: max(0, paydown * 100 + n.extraCards - n.cut(.cards)), color: .orange),
                        .init(name: "Trips", amount: max(0, n.tripCost - n.cut(.trips)), color: .cyan),
                        .init(name: "Goals", amount: max(0, store.goalsSetAside(in: month) - n.cut(.goals)), color: .purple),
                        .init(name: "To spend", amount: n.toSpend, color: .blue),
                    ], income: n.income, carried: n.carried)
                }
                statusSection(n)
                if n.short { whyItDoesntFit(n) }
                incomeSection(n)
                prioritiesSection(n).id("priorities")
                limitsSection(n)
            }
            .onAppear {
                // `-planScroll` opens at the sliders (used for screenshots).
                guard ProcessInfo.processInfo.arguments.contains("-planScroll") else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { proxy.scrollTo("priorities", anchor: .top) }
            }
            }
            .alert("This plan spends more than you make", isPresented: $confirmOver) {
                Button("Save anyway", role: .destructive) { save(); dismiss() }
                Button("Keep editing", role: .cancel) {}
            } message: {
                Text("After bills, savings, cards and trips, there’s \(Money.short(-numbers().toSpend)) less than nothing for everyday spending.")
            }
            .navigationTitle("Plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if numbers().toSpend < 0 { confirmOver = true } else { save(); Haptics.success(); dismiss() }
                    }
                }
            }
            .onAppear(perform: load)
            .sheet(isPresented: $showWhatGives) { OverrunSheet(month: month, focus: nil) }
            .sheet(item: $checkingBills) { line in
                BillCategorySheet(categoryId: line.category.id,
                                  monthName: month.formatted(.dateTime.month(.wide))) {
                    store.undoable("\(line.category.name) paid for the month") { store.markBillCategoryDone(line.category.id) }
                }
            }
        }
    }

    private func incomeSection(_ n: Numbers) -> some View {
        Section {
            Toggle(isOn: $useUsual.animation()) {
                LabeledContent("Use my usual income", value: Money.short(n.usualIncome))
            }
            if !useUsual {
                amountRow("Income to plan for", $plannedIncome)
            }
            ForEach(store.incomeSources(before: month)) { source in
                IncomeSourceRow(source: source)
            }
            LabeledContent("Bills (expected)", value: "–" + Money.short(n.base.bills))
        } header: {
            Text(month.formatted(.dateTime.month(.wide)))
        } footer: {
            HStack(alignment: .firstTextBaseline) {
                Text(incomeFooter(n))
                Spacer(minLength: 8)
                LearnMore(topic: .income)
            }
        }
    }

    private func incomeFooter(_ n: Numbers) -> String {
        let planned = plannedIncome * 100
        guard !useUsual, planned > 0 else {
            return "\(Money.short(n.base.incomeReceived)) in so far"
        }
        if n.usualIncome > 0 && planned > n.usualIncome {
            return "\(Money.short(planned - n.usualIncome)) above your usual · \(Money.short(n.base.incomeReceived)) in so far"
        }
        return "\(Money.short(n.base.incomeReceived)) in so far"
    }

    private func prioritiesSection(_ n: Numbers) -> some View {
        // Sliders reach as far as income after bills; cards stop at what's owed.
        let room = max(0, (n.income - n.base.bills) / 100)
        let owedDollars = (n.owed + 99) / 100
        return Section {
            SliderRow(label: "Savings each month", dollars: $savings, maxDollars: max(savings, room),
                      tint: Theme.accent, note: savings > 0 ? "\(Money.short(savings * 1200)) a year" : "Pay yourself first.")
            amountRow("Extra just this month", $extra)
            SliderRow(label: "Card paydown", dollars: $paydown,
                      maxDollars: max(paydown, n.owed > 0 ? min(room, owedDollars) : room),
                      tint: .orange, note: cardsNote(n.owed))
            if store.data.tripsOff != true {
                SliderRow(label: "Trips each month", dollars: $trips, maxDollars: max(trips, room),
                          tint: .cyan, note: tripsNote)
            }
            if !store.goals.isEmpty {
                LabeledContent("Goals each month") {
                    Text(Money.short(store.goalsSetAside(in: month))).monospacedDigit()
                }
            }
            if let summary = store.cutsSummary(in: month) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Paid for overspending").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.over)
                    Text("This month you \(summary). Next month is back to the amounts above.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            LabeledContent("To spend") {
                Text(Money.short(n.toSpend)).fontWeight(.bold)
                    .foregroundStyle(n.toSpend >= 0 ? Theme.accent : Theme.over)
            }
        } header: {
            Text("Pay yourself first")
        } footer: {
            if n.extraSavings > 0 { Text("The extra ends with the month.") }
        }
    }

    private func cardsNote(_ owed: Cents) -> String {
        guard owed > 0 else { return "No balance carried; this month's charges are paid as usual." }
        guard paydown > 0 else { return "\(Money.short(owed)) carried. Balance won't go down." }
        let months = Int((Double(owed) / Double(paydown * 100)).rounded(.up))
        return "\(Money.short(owed)) carried · clear in about \(months) month\(months == 1 ? "" : "s")"
    }

    private var tripsNote: String {
        if trips > 0 { return "\(Money.short(trips * 1200)) a year for trips" }
        let own = store.tripScheduleSetAside(in: month)
        return own > 0 ? "At $0, each trip saves its share: \(Money.short(own)) this month." : "Nothing set aside for trips."
    }

    /// When limits don't fit: how far, and where the rest of the gap is.
    /// Cutting limits only goes so far, so bills holding more than usual,
    /// a pay-back, savings and trips are each named with what they take,
    /// and a bills category can be checked right here.
    private func whyItDoesntFit(_ n: Numbers) -> some View {
        let gap = n.committed - n.toSpend
        let bills = store.billsAboveUsual(in: month)
        let fitted = store.committedSpending(limits: n.recommended, in: month) - n.toSpend
        let payback = store.paybacks(in: month).first
        return Section {
            Text("Limits are \(Money.short(gap)) more than the \(Money.short(n.toSpend)) left to spend after bills, savings and the rest.")
                .font(.subheadline)
            ForEach(bills) { line in
                Button { checkingBills = line } label: {
                    AmountRow {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(line.category.name): \(Money.short(line.expected)) this month")
                            Text("Usually \(Money.short(line.usual)). Tap to see what’s counted: a new bill, one paid twice, or one to stop.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    } amount: {
                        Text("+\(Money.short(line.expected - line.usual))").monospacedDigit().foregroundStyle(Theme.warning)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let payback {
                let p = payback.payback
                AmountRow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Paying back \(store.month(-1, from: p.start).formatted(.dateTime.month(.wide)))")
                        Text(p.months > 1 ? "\(payback.index + 1) of \(p.months)" : "All of it this month")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } amount: {
                    Text("−\(Money.short(p.share(payback.index)))").monospacedDigit()
                }
                if p.months < 3, store.isInMonth(p.start, store.currentMonth) {
                    Button("Spread it over 3 months instead") {
                        withAnimation { store.spreadPayback(p.id, over: 3) }
                    }
                }
            }
            if savings > 0 || trips > 0 || paydown > 0 {
                Text("Savings \(Money.short(savings * 100)), card paydown \(Money.short(paydown * 100)) and trips \(Money.short(n.tripCost)) come first. Lowering one above, for this month, makes room.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Button {
                remember(atTop: false)
                withAnimation { limits = dollars(n.recommended) }
                fixNote = fitted > 50
                    ? "Limits cut as far as Upside will go on its own. \(Money.short(fitted)) is still more than you have: it has to come from bills, savings, trips or income."
                    : "Limits cut to fit what you have. Change any of them, then tap Save."
            } label: {
                Text(fitted > 50 ? "Cut limits as far as they’ll go" : "Fit limits to what I have")
                    .frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.bordered).tint(Theme.accent)
        } header: {
            Text("Why it doesn’t fit")
        } footer: {
            Text(fitted > 50
                 ? "Even cut as far as they’ll go, limits are \(Money.short(fitted)) over. Upside won’t cut a flexible category by more than 60%, or below what’s already spent."
                 : "Fitting cuts the most flexible categories (dining, shopping) the most.")
        }
    }

    private func limitsSection(_ n: Numbers) -> some View {
        let adjusting = mode != .planning && !store.isPlanningWindow(month)
        let monthName = month.formatted(.dateTime.month(.wide))
        let snapshot = store.data.originalLimits?[BudgetStore.monthKey(month)]
        return Section {
            if adjusting {
                // One row, one tap: the row is the link (a Learn more inside a
                // row also drew the row's chevron, two things saying one).
                NavigationLink {
                    HowItWorksView(focus: .planning)
                } label: {
                    Text("\(monthName)’s plan is set. Changes now are adjustments.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            // The main action of this section: a full-width filled button,
            // with what it does underneath.
            // The one action for limits; what it says depends on the situation.
            // One action, and only when it makes sense: while planning, start
            // from what you usually spend; once the month is underway, cover
            // overspending (this month only, nothing else moves).
            let overs = overCount()
            VStack(spacing: 8) {
                if !adjusting {
                    Button {
                        remember(atTop: false)
                        withAnimation { limits = dollars(n.recommended) }
                        fixNote = "Limits set from what you usually spend, fit to what you have. Change any of them, then tap Save."
                    } label: {
                        Text("Start from what you usually spend")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .tint(Theme.accent)
                    Text("Fills every limit from what you usually spend, fit to what you have.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                } else if n.short || store.overrunCost(in: month).needed > 0 {
                    // One problem, one sentence, one button.
                    let edited = limits != loadedLimits
                    VStack(alignment: .leading, spacing: 8) {
                        Label(n.short
                              ? "Limits are \(Money.short(n.committed - n.toSpend)) more than you have"
                              : "\(overs) categor\(overs == 1 ? "y is" : "ies are") over",
                              systemImage: "exclamationmark.circle.fill")
                            .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.over)
                        Text("Something has to give this month. You choose what.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Button {
                            showWhatGives = true
                        } label: {
                            Text("Choose what gives").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent).buttonBorderShape(.capsule).controlSize(.large)
                        .tint(Theme.accent)
                        .disabled(edited)
                        if edited {
                            Text("Save your changes first, then come back to choose.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                } else if overs > 0 {
                    // Already paid for, or money no limit uses covers it: say so quietly, no button.
                    let summary = store.cutsSummary(in: month)
                    Label("\(overs) categor\(overs == 1 ? "y is" : "ies are") over, and it's paid for: "
                          + (summary.map { "this month you \($0)." } ?? "money not in a limit covers it.")
                          + " Nothing else to do.",
                          systemImage: "checkmark.circle.fill")
                        .font(.footnote).foregroundStyle(.secondary)
                } else if fixNote == nil {
                    Text("Nothing is over its limit. To change a limit, type in it.")
                        .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
                if !fixAtTop { fixResult(n) }
            }
            .padding(.vertical, 4)
            .listRowSeparator(.hidden)
            // Categories with no limit, no usual and nothing spent wait behind a button.
            let unused = store.everydayCategories.filter { c in
                (limits[c.id] ?? 0) == 0 && (store.averageSpent(c.id, before: month) ?? 0) == 0
                    && store.spent(c.id, in: month) == 0
            }
            let unusedIds = Set(unused.map(\.id))
            ForEach(store.everydayCategories.filter { showUnused || !unusedIds.contains($0.id) }) { c in
                LimitPlanRow(name: c.name,
                             usual: store.averageSpent(c.id, before: month) ?? 0,
                             spentSoFar: store.spent(c.id, in: month),
                             // Suggestions only while planning, where a button applies them.
                             recommended: adjusting ? nil : n.recommended[c.id],
                             monthName: monthName,
                             underway: adjusting,
                             covered: (limits[c.id] == loadedLimits[c.id] && store.plannedLimit(c, in: month) != c.limit)
                                || (thisMonthOnly[c.id].map { $0.shown == limits[c.id] } ?? false),
                             planned: plannedLabel(c.id, snapshot),
                             stepNote: stepNote(c),
                             // Advice for setting limits, so only while planning the month.
                             bigCut: !adjusting && stepGoal(c) == nil && store.isBigCut(limits[c.id] ?? 0, for: c)
                                 ? "Usual \(Money.short(store.averageSpent(c.id, before: month) ?? 0)): a big cut" : nil,
                             onStep: { startStep(c) },
                             onStopStep: { stepGoals[c.id] = nil; stopSteps.insert(c.id) },
                             dollars: Binding(get: { limits[c.id] ?? 0 }, set: { limits[c.id] = max(0, $0) }))
            }
            if !unused.isEmpty {
                Button {
                    withAnimation { showUnused.toggle() }
                } label: {
                    Text(showUnused ? "Hide unused" : "Show \(unused.count) unused: " + unused.prefix(3).map(\.name).joined(separator: ", ")
                         + (unused.count > 3 ? "…" : ""))
                        .font(.subheadline)
                }
            }
            // Only money nothing uses: not limits, and not overspending.
            let spare = (n.toSpend - n.committed) / 1000 * 10
            if spare >= 10 {
                Button("Save the \(Money.short(spare * 100)) not in a limit") { withAnimation { savings += spare } }
            }
        } header: {
            Text("Everyday limits")
        } footer: {
            HStack(alignment: .firstTextBaseline) {
                Text(limitsFooter(n))
                    .foregroundStyle(!n.short ? Color.secondary : Theme.over)
                Spacer(minLength: 8)
                LearnMore(topic: .month)
            }
        }
    }

    /// The goal a category is stepping down to (dollars), counting
    /// changes not saved yet.
    private func stepGoal(_ c: Category) -> Int? {
        if let staged = stepGoals[c.id] { return staged }
        return stopSteps.contains(c.id) ? nil : c.goalLimit.map { $0 / 100 }
    }

    private func stepNote(_ c: Category) -> String? {
        guard let goal = stepGoal(c) else { return nil }
        var limit = (limits[c.id] ?? 0) * 100, months = 0
        while limit > goal * 100 && months < 60 {
            limit = BudgetStore.stepOnce(limit, toward: goal * 100)
            months += 1
        }
        return months == 0 ? "At its goal" : "Steps down to \(Money.short(goal * 100)) · about \(months) month\(months == 1 ? "" : "s")"
    }

    /// Keep the goal you typed, but start this month near what you usually
    /// spend; it drops 10% each month you stay within it.
    private func startStep(_ c: Category) {
        let goal = limits[c.id] ?? 0
        let usual = store.averageSpent(c.id, before: month) ?? goal * 100
        let start = max(goal * 100, BudgetStore.round10(Double(usual) * BudgetStore.stepShare), store.spentFloor(c, in: month))
        stopSteps.remove(c.id)
        withAnimation {
            stepGoals[c.id] = goal
            limits[c.id] = start / 100
        }
    }

    /// The one thing that doesn't fit, if any, with one way to fix it.
    /// Savings is never the fix: only its own slider changes it.
    @ViewBuilder private func statusSection(_ n: Numbers) -> some View {
        let gap = store.realityGap(toSpend: n.toSpend)
        if n.toSpend < 0 {
            let over = (-n.toSpend + 99) / 100
            Section {
                Text("Bills, savings, cards and trips are more than you make.")
                    .font(.subheadline)
                if trips > 10 || paydown > 0 {
                    Button { fitIncome(over) } label: {
                        Label("Make it fit", systemImage: "wand.and.stars").fontWeight(.semibold)
                    }
                }
                if fixAtTop { fixResult(n) }
            } header: {
                Label("\(Money.short(over * 100)) more than you make", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.over).textCase(nil).font(.subheadline.weight(.semibold))
            } footer: {
                Text(trips > 10 || paydown > 0 ? "Trips first, then cards. Never savings."
                                               : "Lower savings, or plan on more income.")
            }
        } else if gap >= 5_000 {
            Section {
                Text("You usually spend \(Money.short(gap)) more on everyday things than you have to spend.")
                    .font(.subheadline)
            } header: {
                Label("Plan vs. what you usually spend", systemImage: "scalemass.fill")
                    .foregroundStyle(Theme.warning).textCase(nil).font(.subheadline.weight(.semibold))
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Put less toward trips, or step down big cuts.")
                    Spacer(minLength: 8)
                    LearnMore(topic: .planning)
                }
            }
        }
    }

    private func remember(atTop: Bool) {
        undo = (limits, trips, paydown)
        fixAtTop = atTop
    }

    /// Right under the button you pressed: where you ended up, what
    /// changed, and Undo.
    @ViewBuilder private func fixResult(_ n: Numbers) -> some View {
        if let fixNote {
            let fits = n.toSpend >= 0 && !n.short
            VStack(alignment: .leading, spacing: 6) {
                Label(fits ? "Fits: limits \(Money.short(n.total)) of \(Money.short(n.toSpend)) to spend"
                           : n.toSpend < 0 ? "Still \(Money.short(-n.toSpend)) more than you make"
                           : "Still \(Money.short(n.committed - n.toSpend)) short",
                      systemImage: fits ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(fits ? Theme.accent : Theme.warning)
                Text(fixNote).font(.footnote).foregroundStyle(.secondary)
                if undo != nil {
                    Button("Undo") {
                        guard let undo else { return }
                        withAnimation { limits = undo.limits; trips = undo.trips; paydown = undo.paydown }
                        self.undo = nil
                        self.fixNote = nil
                    }
                    .font(.footnote.weight(.semibold)).buttonStyle(.borderless)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    /// Over income: less toward trips first (keeping $10 so each trip still
    /// saves a share), then card paydown. Never savings.
    private func fitIncome(_ over: Int) {
        remember(atTop: true)
        var gap = over
        var parts: [String] = []
        let fromTrips = min(max(0, trips - 10), gap)
        let fromCards = min(paydown, gap - fromTrips)
        withAnimation { trips -= fromTrips; paydown -= fromCards }
        gap -= fromTrips + fromCards
        if fromTrips > 0 { parts.append("\(Money.short(fromTrips * 100)) less for trips") }
        if fromCards > 0 { parts.append("\(Money.short(fromCards * 100)) less on cards") }
        if gap > 0 { parts.append("still \(Money.short(gap * 100)) over: lower savings with its slider if you need to") }
        fixNote = "Changed: " + parts.joined(separator: ", ") + ". Tap Save to keep it."
    }

    /// The month's plan for a category when its limit now differs from it.
    private func plannedLabel(_ id: String, _ snapshot: [String: Cents]?) -> String? {
        guard let snapshot else { return nil }
        let was: Cents = snapshot[id] ?? 0
        let now: Cents = (limits[id] ?? 0) * 100
        guard was != now else { return nil }
        return was > 0 ? Money.short(was) : "none"
    }

    /// Recommended limits in dollars. Notes the ones raised only because of
    /// this month's spending, so Save keeps those to this month.
    private func dollars(_ recommended: [String: Cents]) -> [String: Int] {
        for c in store.everydayCategories {
            if let r = recommended[c.id], let standing = store.standingInstead(of: r, for: c) {
                thisMonthOnly[c.id] = (r / 100, standing)
            } else {
                thisMonthOnly[c.id] = nil
            }
        }
        return recommended.mapValues { $0 / 100 }
    }

    /// Limits plus usual spending for categories without one.
    private func limitsTotal(_ limits: [String: Int]) -> Cents {
        let set = setLimits(limits)
        return store.everydayCategories.reduce(0) { sum, c in
            sum + (set[c.id] ?? store.averageSpent(c.id, before: month) ?? 0)
        }
    }

    /// The limits that are set, in cents. In Plan, 0 means "no limit" (your
    /// usual counts), except a limit already lowered to $0 this month (by
    /// choosing what gives) and left alone: that one is $0, as on Budget.
    private func setLimits(_ limits: [String: Int]) -> [String: Cents] {
        store.everydayCategories.reduce(into: [:]) { result, c in
            let dollars = limits[c.id] ?? 0
            if dollars > 0 {
                result[c.id] = dollars * 100
            } else if loadedLimits[c.id] == 0, store.plannedLimit(c, in: month) == 0 {
                result[c.id] = 0
            }
        }
    }

    /// Categories whose (unsaved) limit is less than what's spent.
    private func overCount() -> Int {
        store.everydayCategories.filter { c in
            let dollars = limits[c.id] ?? 0
            return dollars > 0 && store.spent(c.id, in: month) > dollars * 100
        }.count
    }

    private func limitsFooter(_ n: Numbers) -> String {
        let fits = !n.short
        let over = n.committed - n.total
        return (fits ? "Limits \(Money.short(n.total)) of \(Money.short(n.toSpend))"
                     : "Limits \(Money.short(n.total)) · \(Money.short(n.committed - n.toSpend)) more than you have")
            + (over > 0 ? " · \(Money.short(over)) spent past limits" : "")
    }

    private func load() {
        plannedIncome = (store.data.priorities?.plannedIncome ?? 0) / 100
        useUsual = store.data.priorities?.plannedIncome == nil
        extra = (store.plan.map { store.isInMonth($0.month, month) ? $0.goal : 0 } ?? 0) / 100
        savings = (store.data.priorities?.savings ?? 0) / 100
        paydown = (store.data.priorities?.cardPaydown ?? 0) / 100
        trips = (store.data.tripFund?.monthly ?? 0) / 100
        // Show this month as it stands, including anything covered.
        limits = Dictionary(uniqueKeysWithValues: store.everydayCategories.map {
            ($0.id, (store.plannedLimit($0, in: month) ?? 0) / 100)
        })
        loadedLimits = limits
        loaded = Loaded(savings: savings, paydown: paydown, trips: trips, extra: extra,
                        plannedIncome: plannedIncome, useUsual: useUsual)
    }

    private func save() {
        store.data.priorities = Priorities(savings: savings * 100, cardPaydown: paydown * 100,
                                           plannedIncome: !useUsual && plannedIncome > 0 ? plannedIncome * 100 : nil)
        store.savePlanLimits(limits, loaded: loadedLimits, extra: extra * 100, in: month,
                             thisMonthOnly: thisMonthOnly, planning: mode == .planning)
        for id in stopSteps { store.stopStepDown(id) }
        for (id, goal) in stepGoals { store.stepDown(id, to: goal * 100) }
        store.recordMonthSnapshot()
        if trips > 0 {
            let fund = store.data.tripFund
            store.data.tripFund = TripFund(monthly: trips * 100, start: fund?.start ?? month,
                                           startingBalance: fund?.startingBalance ?? 0)
        } else {
            store.data.tripFund = nil
        }
    }

    private func amountRow(_ label: String, _ value: Binding<Int>) -> some View {
        HStack {
            Text(label)
            Spacer()
            TextField("$0", value: value, format: .currency(code: "USD").precision(.fractionLength(0)))
                .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                .font(.headline).frame(maxWidth: 130)
        }
    }
}

private struct LimitPlanRow: View {
    let name: String
    let usual: Cents
    var spentSoFar: Cents = 0
    let recommended: Cents?
    var monthName = ""
    /// The month is underway: show what's spent rather than a suggestion.
    var underway = false
    /// Changed for this month by Cover or Save extra.
    var covered = false
    /// What the month's plan had, when this month's limit was adjusted.
    var planned: String? = nil
    /// "Steps down to $1,120 · about 9 months".
    var stepNote: String? = nil
    /// "Usual $3,099: a big cut", for a limit far under your usual.
    var bigCut: String? = nil
    var onStep: (() -> Void)? = nil
    var onStopStep: (() -> Void)? = nil
    @Binding var dollars: Int

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                // Underway: what's spent (and the usual, for scale). Planning: the
                // usual, and what Start from usual would set.
                let base = underway && spentSoFar > 0
                    ? "spent \(Money.short(spentSoFar))" + (usual > 0 ? " · usual \(Money.short(usual))" : "")
                    : spentSoFar > usual ? "\(Money.short(spentSoFar)) spent so far" : "usual \(Money.short(usual))"
                Text(recommended.map { "\(base) → \(Money.short($0))" } ?? base)
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                // At most one short tag, in gray: notes, not warnings.
                if covered {
                    Text(planned.map { "\(monthName) only · planned \($0)" } ?? "\(monthName) only")
                        .font(.caption).foregroundStyle(.secondary)
                } else if let planned {
                    Text("Changed from \(planned)").font(.caption).foregroundStyle(.secondary)
                }
                if let stepNote {
                    HStack(spacing: 8) {
                        Label(stepNote, systemImage: "chart.line.downtrend.xyaxis").font(.caption).foregroundStyle(Theme.accent)
                        if let onStopStep {
                            Button("Stop", action: onStopStep).font(.caption.weight(.semibold)).buttonStyle(.borderless)
                        }
                    }
                } else if let bigCut {
                    Text(bigCut).font(.caption).foregroundStyle(Theme.warning)
                    if let onStep {
                        Button("Step down to it instead", action: onStep)
                            .font(.caption.weight(.semibold)).buttonStyle(.borderless).tint(Theme.accent)
                    }
                }
            }
            Spacer()
            TextField("No limit", value: $dollars, format: .currency(code: "USD").precision(.fractionLength(0)))
                .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(maxWidth: 110)
        }
    }
}

/// One paycheck in the pot: whose it is (tap to change), how often it
/// comes, and what it adds to a normal month.
private struct IncomeSourceRow: View {
    @Environment(BudgetStore.self) private var store
    let source: BudgetStore.IncomeSource

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Merchant.clean(source.name)).oneLine()
                Menu {
                    ForEach(Owner.pickable) { owner in
                        Button(store.people.name(owner)) { store.setIncomeOwner(source.id, owner) }
                    }
                } label: {
                    Text(detail).font(.caption).foregroundStyle(source.stopped ? Theme.over : Theme.accent)
                }
            }
            Spacer()
            Text(source.stopped ? "not counted" : Money.short(source.monthly) + "/mo")
                .font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
        }
    }

    private var detail: String {
        let who = source.owner == .unassigned ? "Whose is this?" : store.people.name(source.owner)
        if source.stopped { return who + " · stopped" }
        if source.estimated { return who + " · estimated from recent pay" }
        switch source.cadence {
        case .weekly: return who + " · weekly"
        case .biweekly: return who + " · every 2 weeks"
        case .other: return who
        }
    }
}

/// A plan amount you can drag or type, with what it means underneath.
private struct SliderRow: View {
    let label: String
    @Binding var dollars: Int
    let maxDollars: Int
    let tint: Color
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label)
                Spacer()
                TextField("$0", value: $dollars, format: .currency(code: "USD").precision(.fractionLength(0)))
                    .keyboardType(.numberPad).multilineTextAlignment(.trailing)
                    .font(.headline).frame(maxWidth: 130)
            }
            Slider(value: Binding(get: { Double(min(dollars, maxDollars)) },
                                  set: { dollars = Int($0.rounded()) }),
                   in: 0...Double(max(maxDollars, 25)), step: 25)
                .tint(tint)
                .accessibilityLabel(label)
            Text(note).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

/// Where the month's income goes, as one bar: bills, savings, cards,
/// trips and what's left to spend. Dragging a slider moves the slices.
private struct PlanSplit: View {
    struct Part: Identifiable {
        var name: String
        var amount: Cents
        var color: Color
        var id: String { name }
    }
    let parts: [Part]
    let income: Cents
    /// Last month's money given a job this month, rollover and funded bills.
    var carried: Cents = 0

    var body: some View {
        let shown = parts.filter { $0.amount > 0 }
        let available = income + carried
        let total = max(available, shown.reduce(0) { $0 + $1.amount }, 1)
        let over = shown.reduce(0) { $0 + $1.amount } - available
        VStack(alignment: .leading, spacing: 10) {
            Text("\(Money.short(income)) a month").font(.headline)
            if carried > 0 {
                Text("+ \(Money.short(carried)) from last month and funds").font(.caption).foregroundStyle(.secondary)
            } else if carried < 0 {
                Text("− \(Money.short(-carried)) paying back overspending").font(.caption).foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(shown) { part in
                        Rectangle().fill(part.color)
                            .frame(width: max(2, geo.size.width * CGFloat(part.amount) / CGFloat(total) - 2))
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(height: 14)
            .clipShape(Capsule())
            .animation(.snappy, value: parts.map(\.amount))
            LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)],
                      spacing: 6) {
                ForEach(parts.filter { $0.amount != 0 }) { part in
                    HStack(spacing: 6) {
                        Circle().fill(part.color).frame(width: 8, height: 8)
                        Text(part.name).foregroundStyle(.secondary)
                        Text(Money.short(part.amount)).monospacedDigit()
                            .foregroundStyle(part.amount < 0 ? Theme.over : .primary)
                    }
                    .font(.caption)
                }
            }
            if over > 0 {
                Text("\(Money.short(over)) more than your income").font(.caption.weight(.semibold)).foregroundStyle(Theme.over)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
