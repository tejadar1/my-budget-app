import SwiftUI

// MARK: - Month check-in

/// Last month's wrap-up, one decision per screen, each with the facts
/// written out first: what was planned, what happened, where the money is.
struct CheckInSheet: View {
    @Environment(BudgetStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let openPlan: () -> Void
    /// How many decisions there were when the sheet opened, for "1 of 3".
    @State private var total = 0

    struct Choice: Identifiable {
        let title: String
        var note: String? = nil
        let action: () -> Void
        var id: String { title }
    }

    struct Step {
        let symbol: String
        let title: String
        let message: String
        let choices: [Choice]
    }

    var body: some View {
        NavigationStack {
            Group {
                if let check = store.monthCheckIn() {
                    let all = steps(check)
                    if let step = all.first { stepView(step, number: max(1, total - all.count + 1)) }
                } else {
                    done
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(.systemGroupedBackground))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(store.monthCheckIn() == nil ? "Done" : "Later") { dismiss() }
                }
            }
        }
        .onAppear { total = store.monthCheckIn().map { steps($0).count } ?? 0 }
    }

    private var lastMonth: Date { store.month(-1, from: store.currentMonth) }
    private var lastName: String { lastMonth.formatted(.dateTime.month(.wide)) }
    private var thisName: String { store.currentMonth.formatted(.dateTime.month(.wide)) }
    private var title: String { "Wrap up \(lastName)" }

    private func stepView(_ step: Step, number: Int) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            if total > 1 {
                Text("\(number) of \(total)").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
            Image(systemName: step.symbol).font(.system(size: 40)).foregroundStyle(Theme.accent)
            Text(step.title).font(.title2.bold())
            Text(step.message).font(.body).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            ForEach(Array(step.choices.enumerated()), id: \.element.id) { index, choice in
                VStack(spacing: 6) {
                    Button { withAnimation(.snappy) { choice.action() } } label: {
                        Text(choice.title).font(.headline).frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(index == 0 ? AnyPrimitiveButtonStyle(.borderedProminent) : AnyPrimitiveButtonStyle(.bordered))
                    .tint(Theme.accent)
                    if let note = choice.note {
                        Text(note).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }
            }
        }
        .id(step.title)
        .transition(.asymmetric(insertion: .slide(from: .trailing), removal: .opacity))
    }

    private var done: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "checkmark.circle.fill").font(.system(size: 56)).foregroundStyle(Theme.accent)
            Text("\(lastName) is wrapped up").font(.title2.bold())
            Text("Next, set \(thisName)’s plan. Your recap at the end of \(thisName) compares with it.")
                .foregroundStyle(.secondary).multilineTextAlignment(.center)
            Spacer()
            Button(action: openPlan) {
                Text("Plan \(thisName)").font(.headline).frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.accent)
            Button { dismiss() } label: {
                Text("Not now").font(.headline).frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(.bordered)
            .tint(Theme.accent)
        }
        .frame(maxWidth: .infinity)
    }

    private func steps(_ check: BudgetStore.CheckIn) -> [Step] {
        let plan = store.monthPlan(check.month)
        let m = check.month
        var steps: [Step] = []
        if check.savingsShort > 0 {
            let saved = max(0, store.savedAndInvested(in: m))
            let amount = Money.short(check.savingsShort)
            steps.append(Step(
                symbol: "banknote",
                title: "\(amount) didn’t make it to savings",
                message: "You planned to save \(Money.short(plan.savings)) in \(lastName), and \(Money.short(saved)) went in. The other \(amount) should still be in checking.",
                choices: [
                    Choice(title: "Save \(amount) in \(thisName)",
                           note: "Adds it to \(thisName)’s savings. Your spending money doesn’t change.") {
                        store.catchUp(.savings, check.savingsShort, for: m)
                    },
                    Choice(title: "Skip it", note: "It stays in checking.") { store.letGo(.savings, for: m) },
                ]))
        }
        if check.usedTotal > 0 {
            steps.append(usedStep(check))
        }
        if check.cardsShort > 0 {
            let paid = max(0, store.extraCardPayoff(in: m))
            let amount = Money.short(check.cardsShort)
            steps.append(Step(
                symbol: "creditcard",
                title: "\(amount) didn’t go to your cards",
                message: "You planned to pay down \(Money.short(plan.cardPaydown)) on cards in \(lastName), and \(Money.short(paid)) went toward them. The other \(amount) should still be in checking.",
                choices: [
                    Choice(title: "Pay \(amount) more in \(thisName)",
                           note: "Adds it to \(thisName)’s card paydown. Your spending money doesn’t change.") {
                        store.catchUp(.cards, check.cardsShort, for: m)
                    },
                    Choice(title: "Skip it", note: "It stays in checking.") { store.letGo(.cards, for: m) },
                ]))
        }
        if check.unspent > 0 {
            let amount = Money.short(check.unspent)
            let math = "\(lastName) had \(Money.short(plan.toSpend)) to spend and \(Money.short(plan.everydaySpent)) was spent."
            if check.unspentFree == 0 && check.overThisMonth > 0 {
                // This month is over: the leftover is already paying for it.
                steps.append(Step(
                    symbol: "arrow.uturn.forward.circle",
                    title: "\(amount) left over from \(lastName)",
                    message: "\(math) That \(amount) is still in checking, and \(thisName) is \(Money.short(check.overThisMonth)) over, so it goes toward \(thisName): \(thisName) will be \(Money.short(check.overThisMonth - check.unspent)) over instead. Nothing to move.",
                    choices: [Choice(title: "Count it toward \(thisName)") { store.useLeftover(check, as: .keep) }]))
            } else {
                let free = check.overThisMonth > 0 ? check.unspentFree : check.unspent
                let freeText = Money.short(free)
                let covering = check.overThisMonth > 0
                    ? " \(Money.short(check.overThisMonth)) of it goes toward \(thisName)’s overspending; \(freeText) is free."
                    : ""
                var choices = [Choice(title: "Move \(freeText) to savings", note: "Adds \(freeText) to \(thisName)’s savings.") {
                    store.useLeftover(check, as: .savings)
                }]
                if store.cardsOwed > 0 {
                    choices.append(Choice(title: "Put \(freeText) toward cards") { store.useLeftover(check, as: .cards) })
                }
                choices.append(Choice(title: "Leave it in checking") { store.useLeftover(check, as: .keep) })
                steps.append(Step(
                    symbol: "sparkles",
                    title: "\(amount) left over from \(lastName)",
                    message: "\(math)\(covering) Give it a job so it doesn’t just sit there.",
                    choices: choices))
            }
        }
        if check.overspent > 0 {
            steps.append(overspentStep(check, plan: plan))
        }
        for overrun in check.repeats { steps.append(repeatStep(overrun)) }
        return steps
    }

    /// A category over its limit month after month: bring it back down
    /// (recommended when the budget is tight), ease down, or make the limit
    /// what it really costs when there's room.
    private func repeatStep(_ o: RepeatOverrun) -> Step {
        let name = o.category.name
        let tight = store.shouldCutBack(o)
        let cut = Choice(title: "Bring it back down to \(Money.short(o.limit))",
                         note: "About \(Money.short(o.perWeek)) a week. Its page shows if it’s ahead of pace.") {
            store.answerRepeatOverrun(o, .cutBack)
        }
        var choices: [Choice] = []
        var ease: Choice?
        if let to = o.easeTo {
            ease = Choice(title: "Ease down: \(Money.short(to)) in \(thisName)",
                          note: "Halfway this month, then \(Money.short(o.limit)).") {
                store.answerRepeatOverrun(o, .easeDown)
            }
        }
        var raise: Choice?
        if o.raiseFits {
            raise = Choice(title: "Raise it to \(Money.short(o.usualSpent))",
                           note: "There’s room in your plan for what it really costs.") {
                store.answerRepeatOverrun(o, .raise)
            }
        }
        if tight {
            choices = [cut] + [ease].compactMap { $0 } + [raise].compactMap { $0 }
        } else {
            choices = [raise].compactMap { $0 } + [cut] + [ease].compactMap { $0 }
        }
        let why = tight
            ? (o.raiseFits ? "\(lastName) ended over, so the budget needs it to come down."
                           : "There’s no room in your plan to raise it, so it has to come down.")
            : "There’s room to make the limit what it really costs, or keep it and cut back."
        return Step(symbol: "repeat.circle",
                    title: "\(name) went over \(o.months) months in a row",
                    message: "It’s been about \(Money.short(o.usualSpent)) a month against a \(Money.short(o.limit)) limit. Paying back each month doesn’t fix that. \(why)",
                    choices: choices)
    }

    /// Savings, cards, trips or goals paid for last month's overspending:
    /// one step to make all of it up this month, or let it go.
    private func usedStep(_ check: BudgetStore.CheckIn) -> Step {
        let total = Money.short(check.usedTotal)
        let order: [PlanPriority] = [.savings, .goals, .trips, .cards]
        let parts = order.compactMap { source -> String? in
            guard let amount = check.used[source] else { return nil }
            switch source {
            case .savings: return "\(Money.short(amount)) of savings"
            case .goals: return "\(Money.short(amount)) toward goals"
            case .trips: return "\(Money.short(amount)) of trip money"
            case .cards: return "\(Money.short(amount)) of card paydown"
            case .room: return nil
            }
        }
        let list = ListFormatter.localizedString(byJoining: parts)
        return Step(symbol: "arrow.uturn.backward.circle",
                    title: "\(total) of your plan paid for overspending",
                    message: "In \(lastName), \(list) went to overspending instead. That money was spent, so making it up means putting it back in \(thisName), from \(thisName)’s spending money.",
                    choices: [
                        Choice(title: "Make it all up in \(thisName)",
                               note: "\(thisName)’s spending money is \(total) less.") {
                            store.makeUpUsed(check)
                        },
                        Choice(title: "Let it go", note: "It stays paid for that way; nothing changes in \(thisName).") {
                            store.letGo(.used, for: check.month)
                        },
                    ])
    }

    /// Last month went over: pay it back (all now, or spread out when it
    /// would leave this month with little), and say where it likely came from.
    private func overspentStep(_ check: BudgetStore.CheckIn, plan: MonthPlan) -> Step {
        let m = check.month
        let amount = Money.short(check.overspent)
        let thisToSpend = store.monthPlan(store.currentMonth).toSpend
        let months = BudgetStore.paybackMonths(check.overspent, toSpend: thisToSpend)
        let grew = store.cardsGrew(in: m)
        let onCards = grew * 2 >= check.overspent
        let source = onCards
            ? "Your cards grew \(Money.short(grew)) in \(lastName), so it most likely went on a card. Paying it back keeps it from turning into debt."
            : "It came out of checking or savings. Paying it back keeps overspending from piling up month after month."
        var choices: [Choice] = []
        if months > 1 {
            let each = Payback(id: "", start: store.currentMonth, total: check.overspent, months: months).share(0)
            choices.append(Choice(title: "Spread it: \(Money.short(each)) a month for \(months) months",
                                  note: "All of it at once would take more than a fifth of \(thisName)’s spending money.") {
                store.payBackOverspending(check.overspent, over: months, for: m)
            })
        }
        choices.append(Choice(title: months > 1 ? "Pay it all back in \(thisName)" : "Pay it back in \(thisName)",
                              note: "\(thisName)’s spending money is \(amount) less.") {
            store.payBackOverspending(check.overspent, for: m)
        })
        choices.append(Choice(title: "Savings covered it",
                              note: onCards ? "Only if you moved money out of savings to pay for it."
                                            : "Nothing changes in \(thisName).") {
            store.letGo(.overspent, for: m)
        })
        choices.append(Choice(title: "Change the plan", note: "If the plan was too tight, give spending more room.") {
            store.letGo(.overspent, for: m)
            openPlan()
        })
        return Step(symbol: "exclamationmark.circle",
                    title: "\(lastName) went \(amount) over",
                    message: "You spent \(amount) more than \(lastName)’s plan allowed. \(source)",
                    choices: choices)
    }
}

/// Lets one button pick between two built-in styles.
struct AnyPrimitiveButtonStyle: PrimitiveButtonStyle {
    private let make: (Configuration) -> AnyView
    init<S: PrimitiveButtonStyle>(_ style: S) { make = { AnyView(style.makeBody(configuration: $0)) } }
    func makeBody(configuration: Configuration) -> some View { make(configuration) }
}

// MARK: - Extra income

/// More came in than planned (a bonus, overtime, a third paycheck). It
/// isn't spending money until you say so; saving it is offered first.
struct ExtraIncomeSheet: View {
    @Environment(BudgetStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let plan = store.monthPlan(store.currentMonth)
        let amount = plan.extraIncome
        let text = Money.short(amount)
        let month = store.currentMonth.formatted(.dateTime.month(.wide))
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "dollarsign.circle").font(.system(size: 40)).foregroundStyle(Theme.accent)
                if amount == 0 {
                    Text("Nothing extra right now").font(.title2.bold())
                    Text("When more comes in than \(month)’s plan counted on, you’ll decide here what it’s for.")
                        .foregroundStyle(.secondary)
                } else {
                Text("\(text) more came in than planned").font(.title2.bold())
                Text("\(month)’s plan counted on \(Money.short(plan.income)); \(Money.short(plan.incomeReceived)) came in. Give the extra a job:")
                    .foregroundStyle(.secondary)
                Spacer(minLength: 12)
                choice("Save \(text)", note: "Adds it to \(month)’s savings.", prominent: true) {
                    store.useExtraIncome(amount, as: .savings)
                }
                if store.cardsOwed > 0 {
                    choice("Put it toward cards", note: nil) { store.useExtraIncome(amount, as: .cards) }
                }
                choice("Add it to spending money", note: nil) { store.useExtraIncome(amount, as: .keep) }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Extra income")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(amount == 0 ? "Done" : "Later") { dismiss() } } }
        }
    }

    private func choice(_ title: String, note: String?, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Button {
                action()
                dismiss()
            } label: {
                Text(title).font(.headline).frame(maxWidth: .infinity, minHeight: 34)
            }
            .buttonStyle(prominent ? AnyPrimitiveButtonStyle(.borderedProminent) : AnyPrimitiveButtonStyle(.bordered))
            .tint(Theme.accent)
            if let note { Text(note).font(.footnote).foregroundStyle(.secondary) }
        }
    }
}

// MARK: - Bank

/// Why numbers may be missing and how to fix the connection.
struct BankSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView { BankHealthCard().padding() }
                .background(Color(.systemGroupedBackground))
                .navigationTitle("Bank sync")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
