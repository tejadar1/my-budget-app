import SwiftUI

/// The top of Budget: income, minus bills, savings and trips, leaves
/// "to spend"; the big number is what's left of it. Plan changes happen in
/// Plan (toolbar), so the card only answers "how much can we spend".
struct MonthPlanCard: View {
    @Environment(BudgetStore.self) private var store
    let month: Date
    var onSavings: (() -> Void)? = nil
    /// The plan lines fold away so the card leads with one number, like Wallet.
    @AppStorage("planLinesShown") private var showLines = false

    var body: some View {
        let plan = store.monthPlan(month)
        let isPast = month < store.currentMonth
        VStack(alignment: .leading, spacing: 14) {
            header(plan, isPast: isPast)
            pace(plan, isPast: isPast)
            bar(plan)
            ownerLegend
            planToggle(plan)
            if showLines {
                lines(plan).transition(.slide(from: .top))
            }
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background(plan), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func background(_ plan: MonthPlan) -> AnyShapeStyle {
        plan.leftToSpend >= 0 ? AnyShapeStyle(Theme.heroGradient) : AnyShapeStyle(Color(hex: 0x7F1D1D))
    }

    private func header(_ plan: MonthPlan, isPast: Bool) -> some View {
        let caption = isPast ? month.formatted(.dateTime.month(.wide)).uppercased() : "THIS MONTH"
        let headline: String = plan.leftToSpend >= 0
            ? "\(Money.short(plan.leftToSpend)) \(isPast ? "under" : "left to spend")"
            : "\(Money.short(-plan.leftToSpend)) over"
        return VStack(alignment: .leading, spacing: 4) {
            Text(caption).font(.footnote.weight(.bold)).foregroundStyle(.white.opacity(0.82))
                .padding(.bottom, 10)
            Text(headline)
                .heroNumber(38)
                .minimumScaleFactor(0.5).oneLine(orAtLargeSizes: 2)
            Text(subtitle(plan, isPast: isPast))
                .font(.subheadline).foregroundStyle(.white.opacity(0.86))
        }
    }

    /// Spent so far against an even pace to what there is to spend, like
    /// Screen Time's day: on pace or ahead, at a glance. This month only.
    @ViewBuilder private func pace(_ plan: MonthPlan, isPast: Bool) -> some View {
        if !isPast, plan.toSpend > 0 {
            let days = store.calendar.range(of: .day, in: .month, for: month)?.count ?? 30
            PaceChart(points: store.runningEverydaySpent(in: month), target: plan.toSpend,
                      daysInMonth: days, tint: .white, faint: .white, height: 64)
        }
    }

    @ViewBuilder private func bar(_ plan: MonthPlan) -> some View {
        if plan.toSpend > 0 {
            let fraction = Double(plan.everydaySpent) / Double(plan.toSpend)
            let parts = segments(store.spentByOwner(in: month, everydayOnly: true))
            SplitBar(fraction: fraction, segments: parts, fill: .white, track: .black.opacity(0.3),
                     height: 10, overflow: Theme.over)
        }
    }

    private func planToggle(_ plan: MonthPlan) -> some View {
        Button { withAnimation(.snappy) { showLines.toggle() } } label: {
            HStack(spacing: 6) {
                Text(plan.toSpend >= 0 ? "\(Money.short(plan.toSpend)) to spend this month"
                                       : "⚠︎ Plan is \(Money.short(-plan.toSpend)) over your income")
                    .font(.subheadline.weight(plan.toSpend >= 0 ? .regular : .semibold))
                Spacer()
                Text(showLines ? "Hide" : "Details").font(.subheadline.weight(.semibold))
                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                    .rotationEffect(.degrees(showLines ? 180 : 0))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(showLines ? "Hides the plan" : "Shows income, bills, savings and trips")
    }

    private func lines(_ plan: MonthPlan) -> some View {
        let checks = store.paychecks(in: month)
        let incomeNote: String? = plan.aboveIncomePlan > 0 ? "+\(Money.short(plan.aboveIncomePlan)) more than planned"
            : plan.incomePlanned != nil ? (plan.incomeReceived < plan.income ? "planned · \(Money.short(plan.incomeReceived)) in" : "planned")
            : plan.incomeIsUsual ? "usual"
            : (checks.extra > 0 ? "+\(checks.extra) extra paycheck" : nil)
        let billsNote = plan.billsDue > 0 ? "\(Money.short(plan.billsDue)) left to pay" : "paid"
        let monthly = plan.savings - plan.savingsExtra
        let savingsNote: String? = plan.savings == 0 ? (onSavings != nil ? "pay yourself first" : nil)
            : plan.savingsExtra == 0 ? "every month"
            : monthly == 0 ? "this month only"
            : "\(Money.short(monthly)) monthly + \(Money.short(plan.savingsExtra)) extra"
        return VStack(spacing: 8) {
            NavigationLink(value: Route.income) {
                line("Income", plan.income, note: incomeNote, chevron: true)
            }
            .buttonStyle(.plain)
            NavigationLink(value: Route.bills) {
                line("Bills", -plan.bills, note: billsNote, chevron: true)
            }
            .buttonStyle(.plain)
            Button { onSavings?() } label: {
                line("Savings", -plan.savings, note: savingsNote, chevron: onSavings != nil)
            }
            .buttonStyle(.plain)
            .disabled(onSavings == nil)
            if plan.cardPaydown > 0 || !store.creditCards.isEmpty {
                NavigationLink(value: Route.cards) {
                    line("Card paydown", -plan.cardPaydown, note: cardsNote(plan), chevron: true)
                }
                .buttonStyle(.plain)
            }
            if plan.trips > 0 {
                NavigationLink(value: Route.trips) { line("Trips", -plan.trips, note: nil, chevron: true) }
                    .buttonStyle(.plain)
            }
            if plan.carriedIn != 0 {
                let last = store.month(-1, from: month).formatted(.dateTime.month(.wide))
                line("From \(last)", plan.carriedIn, note: "left over", chevron: false)
            }
            ForEach(store.paybacks(in: month), id: \.payback.id) { item in
                let from = store.month(-1, from: item.payback.start).formatted(.dateTime.month(.wide))
                line("Paying back \(from)", -item.payback.share(item.index),
                     note: item.payback.months > 1 ? "\(item.index + 1) of \(item.payback.months)" : "overspending")
            }
            Divider().overlay(Color.white.opacity(0.4))
            line("To spend", plan.toSpend, note: nil, bold: true)
            // Money nothing uses: not limits, and not spending past them (as Plan counts it).
            let spare = month == store.currentMonth ? plan.toSpend - store.committedSpending(in: month) : 0
            if plan.everydayLimits > 0 && spare >= 1000 {
                Button { onSavings?() } label: {
                    line("Not in a limit", spare, note: "put it toward savings", chevron: true)
                        .opacity(0.85)
                }
                .buttonStyle(.plain)
            }
            line("Spent", -plan.everydaySpent, note: "everyday")
        }
    }

    @ViewBuilder private var ownerLegend: some View {
        if store.people.isSetUp {
            let byOwner = store.spentByOwner(in: month, everydayOnly: true)
            let owners = legendOwners(byOwner)
            HStack {
                ForEach(owners) { owner in
                    HStack(spacing: 6) {
                        Circle().fill(owner.color).frame(width: 8, height: 8)
                            .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 1))
                        Text(store.people.name(owner))
                        Text(Money.short(byOwner[owner] ?? 0)).bold()
                    }
                    .font(.footnote)
                    if owner != owners.last { Spacer(minLength: 4) }
                }
            }
        }
    }

    private func legendOwners(_ byOwner: [Owner: Cents]) -> [Owner] {
        var owners: [Owner] = [.p1]
        if !store.people.p2.isEmpty { owners.append(.p2) }
        owners.append(.shared)
        if (byOwner[.unassigned] ?? 0) > 0 { owners.append(.unassigned) }
        return owners
    }

    /// "paid $420 of $500", or what was charged vs paid; flags a growing balance.
    private func cardsNote(_ plan: MonthPlan) -> String {
        let paid = store.creditCards.reduce(0) { $0 + store.cardMonth($1, month).paid }
        let charged = store.creditCards.reduce(0) { $0 + store.cardMonth($1, month).charged }
        guard plan.cardPaydown > 0 else {
            if !store.growingCards.isEmpty && month == store.currentMonth { return "balance growing" }
            return "charged \(Money.short(charged)) · paid \(Money.short(paid))"
        }
        // Paydown is what's paid beyond new charges.
        let extra = store.extraCardPayoff(in: month)
        let short = plan.cardPaydown - extra
        if short <= 0 { return "\(Money.short(plan.cardPaydown)) paid down ✓" }
        if let days = plan.daysLeft, days <= 10 {
            return "\(Money.short(short)) more to pay by month end"
        }
        return "\(Money.short(max(0, extra))) of \(Money.short(plan.cardPaydown)) paid down"
    }

    private func subtitle(_ plan: MonthPlan, isPast: Bool) -> String {
        if isPast { return "Spent \(Money.short(plan.everydaySpent)) of \(Money.short(plan.toSpend)) to spend" }
        if plan.leftToSpend < 0 {
            return "When the month ends, pay it back next month or from savings."
        }
        guard let days = plan.daysLeft, let perDay = plan.perDay else { return "" }
        if days <= 1 { return "Last day of the month" }
        let line = "\(days) days · about \(Money.short(perDay)) a day"
        // How that compares with the pace so far (after the first few days).
        let day = store.calendar.component(.day, from: store.now())
        guard day >= 4, plan.everydaySpent > 0 else { return line }
        let soFar = plan.everydaySpent / day
        return line + "\nSo far you've spent about \(Money.short(soFar)) a day"
            + (soFar > perDay * 11 / 10 ? ", faster than that." : ".")
    }

    private func line(_ label: String, _ value: Cents, note: String?, bold: Bool = false, chevron: Bool = false) -> some View {
        HStack(spacing: 6) {
            Text(label).font(bold ? Font.subheadline.weight(.bold) : Font.subheadline)
            if let note {
                Text(note).font(.caption).opacity(0.9)
            }
            Spacer()
            Text(amountText(value))
                .font(bold ? Font.subheadline.weight(.bold).monospacedDigit() : Font.subheadline.monospacedDigit())
            if chevron {
                Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).opacity(0.6)
            }
        }
        .contentShape(Rectangle())
    }

    private func amountText(_ value: Cents) -> String {
        value < 0 ? "–" + Money.short(-value) : Money.short(value)
    }
}
