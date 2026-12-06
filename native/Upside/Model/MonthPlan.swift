import Foundation

/// The month top-down: income, minus bills, savings and trips, leaves
/// what you can spend on everyday things. One number to watch: left to spend.
struct MonthPlan: Equatable {
    var income: Cents
    /// Early in the month this is your usual income, not just what's in.
    var incomeIsUsual: Bool
    /// Set when you plan around your own income figure.
    var incomePlanned: Cents? = nil
    /// What's actually arrived this month.
    var incomeReceived: Cents = 0
    var billsPaid: Cents
    var billsDue: Cents
    var savings: Cents
    /// Of `savings`: the one-month extra from "Save money this month".
    var savingsExtra: Cents = 0
    var cardPaydown: Cents = 0
    var trips: Cents
    var everydaySpent: Cents
    /// Sum of everyday limits (not bills or trips), to check they fit.
    var everydayLimits: Cents
    var daysLeft: Int?
    /// Unspent money rolling-over categories carried in from last month.
    var rolledIn: Cents = 0
    /// Set aside for goals (emergency fund, yearly bills, big purchases).
    var goals: Cents = 0
    /// Bills paid from a goal's fund this month: saved in earlier months,
    /// so they don't come out of this month's money again.
    var fundedByGoals: Cents = 0
    /// Last month's leftover put toward savings or cards this month.
    var carriedIn: Cents = 0
    /// Income above the plan still waiting for a job. Not spendable yet.
    var extraIncome: Cents = 0
    /// Earlier overspending paid back out of this month.
    var paidBack: Cents = 0

    var bills: Cents { billsPaid + billsDue }
    var toSpend: Cents { income + carriedIn - paidBack - bills + fundedByGoals - savings - cardPaydown - trips - goals + rolledIn }
    var leftToSpend: Cents { toSpend - everydaySpent }
    var perDay: Cents? { daysLeft.map { leftToSpend > 0 ? leftToSpend / max(1, $0) : 0 } }
    /// How far everyday limits overshoot what there is to spend (0 = fits).
    var limitsOverBy: Cents { max(0, everydayLimits - toSpend) }
    /// How much more than planned has come in (0 when not more).
    var aboveIncomePlan: Cents { incomePlanned.map { max(0, incomeReceived - $0) } ?? 0 }
}

extension BudgetStore {
    var billCategoryIds: Set<String> {
        Set(expenseCategories.filter { $0.group == "Bills" }.map(\.id))
    }

    /// One Bills category this month: paid so far, and what's expected.
    struct BillLine: Identifiable {
        var category: Category
        var paid: Cents
        var usual: Cents
        var expected: Cents
        var id: String { category.id }
        var stillToCome: Cents { max(0, expected - paid) }
    }

    /// What each Bills category expects this month. Past months: what was paid.
    ///
    /// The bills Upside knows (Con Edison, Veolia…) count at what's paid,
    /// or their latest amount while still due. Only the part of the
    /// category's usual (3-month average) those bills don't explain is held
    /// on top, for a bill that varies too much to be recognized, unless
    /// that much has been paid already. With no known bills, the usual is
    /// held. So once every utility bill is paid, a high-winter average
    /// doesn't keep holding money. "All paid" releases the rest yourself.
    func billLines(_ month: Date) -> [BillLine] {
        let isCurrent = month == currentMonth
        let bills = isCurrent ? recurringCharges() : []
        let byCategory = Dictionary(grouping: bills, by: { $0.categoryId ?? "" })
        let done = Set(data.billCategoriesDone ?? [])
        let funded = goalFundedCategories
        return expenseCategories.filter { $0.group == "Bills" }.compactMap { c in
            let paid = spent(c.id, in: month)
            // A stopped bill leaves its category's usual at once.
            let known = byCategory[c.id] ?? []
            let usual = max(0, (averageSpentIncludingStopped(c.id, before: month) ?? 0) - stoppedShare(c.id, before: month, keeping: bills))
            let knownDue = known.filter { !$0.paidThisMonth }.reduce(0) { $0 + $1.amount }
            let expected: Cents
            if !isCurrent || done.contains(Self.paidKey(c.id, month)) {
                expected = paid
            } else if funded.contains(c.id) {
                // A bill with its own goal is saved for there; only count what's
                // actually charged, not its usual every month.
                expected = paid + knownDue
            } else if known.isEmpty {
                expected = max(usual, paid)
            } else {
                let knownUsual = known.reduce(0) { $0 + billUsual($1, before: month, among: known) }
                let paidKnown = max(0, -spendingTransactions.filter { t in
                    t.categoryId == c.id && isInMonth(t.date, month) && known.contains { Self.charge(t, isFor: $0.id) }
                }.reduce(0) { $0 + $1.amount })
                let otherUsual = max(0, usual - knownUsual)
                let otherPaid = max(0, paid - paidKnown)
                expected = paidKnown + knownDue + max(otherUsual, otherPaid)
            }
            return expected > 0 || paid > 0 ? BillLine(category: c, paid: paid, usual: usual, expected: max(expected, paid)) : nil
        }
        .sorted { $0.expected > $1.expected }
    }

    /// What a bills category counts this month, for "what's in this number":
    /// each bill Upside knows with what it paid (or is due), the charges no
    /// known bill explains, and how much of the usual is held for them.
    struct BillBreakdown {
        struct Item: Identifiable {
            var bill: Recurring
            /// Paid this month under its usual name (0 if paid another way, or due).
            var paid: Cents
            var usual: Cents
            var markedPaid: Bool
            var id: String { bill.id }
        }
        var items: [Item]
        /// This month's charges in the category that aren't a known bill's.
        var others: [Transaction]
        var usual: Cents
        /// What the known bills usually come to.
        var knownUsual: Cents
        var line: BillLine?
    }

    func billBreakdown(_ categoryId: String) -> BillBreakdown {
        let month = currentMonth
        let known = recurringCharges().filter { $0.categoryId == categoryId }
        let said = Set(data.billsMarkedPaid ?? [])
        let charges = spendingTransactions.filter { $0.categoryId == categoryId && isInMonth($0.date, month) }
        let items = known.map { bill in
            BillBreakdown.Item(bill: bill,
                               paid: max(0, -charges.filter { Self.charge($0, isFor: bill.id) }.reduce(0) { $0 + $1.amount }),
                               usual: billUsual(bill, before: month, among: known),
                               markedPaid: said.contains(Self.paidKey(bill.id, month)))
        }
        let others = charges.filter { t in !known.contains { Self.charge(t, isFor: $0.id) } }.sorted { $0.date > $1.date }
        let usual = max(0, (averageSpentIncludingStopped(categoryId, before: month) ?? 0) - stoppedShare(categoryId, before: month, keeping: known))
        return BillBreakdown(items: items, others: others, usual: usual,
                             knownUsual: items.reduce(0) { $0 + $1.usual },
                             line: billLines(month).first { $0.category.id == categoryId })
    }

    /// A known bill's usual month (3-month average of its own charges).
    /// Its payments under any wording from the same company count too
    /// ("ACME HOME LOANS" one month, "ACME HOME LOANS FUTURE AMOUNT TRAN"
    /// the next), unless another bill in the category is from that company
    /// or the bill is one price of a store that bills several things.
    func billUsual(_ bill: Recurring, before month: Date, among known: [Recurring]? = nil) -> Cents {
        let all = known ?? recurringCharges()
        let charges = spendingTransactions.filter { isPayment($0, of: bill, among: all) }
        return max(0, -(perAccountAverage(charges, before: month) ?? 0))
    }

    /// Whether `t` is a payment of `bill`: under its own name, or reworded by
    /// the same company at about the same amount, when no other bill in
    /// its category (`among`) is from that company and it isn't one price
    /// of a store that bills several things.
    func isPayment(_ t: Transaction, of bill: Recurring, among known: [Recurring]) -> Bool {
        guard t.categoryId == bill.categoryId else { return false }
        if Self.charge(t, isFor: bill.id) { return true }
        guard !bill.id.contains("|"), let company = Self.companyWord(bill.name) else { return false }
        let others = known.filter { $0.id != bill.id && $0.categoryId == bill.categoryId }
        guard !others.contains(where: { Self.companyWord($0.name) == company }),
              !others.contains(where: { Self.charge(t, isFor: $0.id) }) else { return false }
        // The same bill reworded is about the same amount; a different
        // charge from that company (a yearly premium, a fee) isn't it.
        return Self.companyWord(t.payee) == company && Self.aboutTheSame(-t.amount, bill.amount)
    }

    /// Within 30% of each other: the same bill, reworded or slightly different.
    static func aboutTheSame(_ a: Cents, _ b: Cents) -> Bool {
        abs(a - b) * 10 <= max(a, b) * 3
    }

    /// Bills categories holding at least $50 more than usual this month:
    /// the likely reason limits don't fit (a new bill, two payments, or a
    /// bill counted twice), each worth a look.
    func billsAboveUsual(in month: Date) -> [BillLine] {
        billLines(month)
            .filter { $0.usual > 0 && $0.expected - $0.usual >= 5_000 }
            .sorted { $0.expected - $0.usual > $1.expected - $1.usual }
    }

    /// Spreads a pay-back that starts this month over `months` instead.
    /// One already under way keeps the shares it has paid.
    func spreadPayback(_ id: String, over months: Int) {
        guard var list = data.paybacks, let i = list.firstIndex(where: { $0.id == id }),
              isInMonth(list[i].start, currentMonth) else { return }
        list[i].months = max(1, min(6, months))
        data.paybacks = list
    }

    /// "All paid for the month": a bills category stops holding money for
    /// bills that haven't come, for this month only.
    func markBillCategoryDone(_ categoryId: String) {
        var keys = Set(data.billCategoriesDone ?? [])
        keys.insert(Self.paidKey(categoryId, currentMonth))
        data.billCategoriesDone = keys.sorted()
    }

    func monthPlan(_ month: Date) -> MonthPlan {
        let isCurrent = month == currentMonth
        let actualIncome = income(in: month)
        let usualIncome = averageIncome(before: month) ?? 0
        let lines = billLines(month)
        let billsPaid = lines.reduce(0) { $0 + $1.paid }
        let billsDue = lines.reduce(0) { $0 + $1.stillToCome }
        // A category without a limit still needs its usual spending.
        let everydayLimits = everydayCategories
            .map { limit($0, in: month) ?? averageSpent($0.id, before: month) ?? 0 }.reduce(0, +)
        let planned = isCurrent ? data.priorities?.plannedIncome : nil
        let expected = Self.incomeToPlanOn(planned: planned, usual: usualIncome)
        let monthsPlan = plan(for: month)
        // A finished month keeps the savings and card paydown it had then.
        let snapshot = month < currentMonth ? data.monthSnapshots?[Self.monthKey(month)] : nil
        // Pay yourself first: income above the plan isn't spending money
        // until you give it a job (Needs attention asks). With nothing to
        // expect yet (a new budget, a bank sharing little history), what's
        // come in is all there is to go on, so it all counts.
        let used = monthsPlan?.extraIncomeUsed ?? 0
        let extra = isCurrent && expected > 0 ? max(0, actualIncome - expected - used) : 0
        return MonthPlan(
            income: isCurrent ? Self.incomeToSpend(expected: expected, received: actualIncome, used: used) : actualIncome,
            incomeIsUsual: isCurrent && planned == nil && usualIncome > actualIncome,
            incomePlanned: planned,
            incomeReceived: actualIncome,
            billsPaid: billsPaid,
            billsDue: billsDue,
            savings: max(0, (snapshot?.savings ?? data.priorities?.savings ?? 0) + (monthsPlan?.goal ?? 0) - cut(.savings, in: month)),
            savingsExtra: monthsPlan?.goal ?? 0,
            cardPaydown: max(0, (snapshot?.cardPaydown ?? data.priorities?.cardPaydown ?? 0) + (monthsPlan?.cardExtra ?? 0) - cut(.cards, in: month)),
            // A finished month keeps the trip money it had then, too.
            trips: max(0, (snapshot?.trips ?? tripSetAside(in: month)) - cut(.trips, in: month)) + (monthsPlan?.tripsExtra ?? 0),
            everydaySpent: totalSpent(in: month) - billsPaid,
            everydayLimits: everydayLimits,
            daysLeft: isCurrent ? daysLeftInMonth : nil,
            rolledIn: everydayCategories.reduce(0) { $0 + rolledIn($1, to: month) },
            goals: max(0, goalsSetAside(in: month) - cut(.goals, in: month)) + (monthsPlan?.goalsExtra ?? 0),
            fundedByGoals: goalFundedCategories.reduce(0) { $0 + spent($1, in: month) },
            carriedIn: monthsPlan?.carriedIn ?? 0,
            extraIncome: extra,
            paidBack: paybackDue(in: month))
    }

    /// Lowers everyday limits so they fit what there is to spend, taking
    /// more from flexible categories (shopping, dining) and never more than
    /// 25% of a limit. Returns how much is still over (0 = fits).
    /// The income you entered wins; otherwise your usual. Your usual can
    /// be low when a bank only shares a few weeks of history, so a figure
    /// you typed is trusted, and the plan says when it's above your usual.
    static func incomeToPlanOn(planned: Cents?, usual: Cents) -> Cents {
        planned ?? usual
    }

    /// This month's income to spend from: what you expect, plus extra that's
    /// come in only once you've given it a job. With nothing to expect yet,
    /// what's come in. Budget and Plan both use this.
    static func incomeToSpend(expected: Cents, received: Cents, used: Cents) -> Cents {
        guard expected > 0 else { return received }
        return max(expected, min(received, expected + used))
    }

    /// What's owed across visible credit cards right now.
    var cardsOwed: Cents { creditCards.reduce(0) { $0 + max(0, -$1.balance) } }

    /// The balance you're carrying: what's owed minus this month's new
    /// charges, which normal payments cover. Paydown targets this.
    var cardsCarried: Cents {
        let charged = creditCards.reduce(0) { $0 + cardMonth($1, currentMonth).charged }
        return max(0, cardsOwed - charged - businessOnCards)
    }

    /// Business purchases carried on cards from earlier months, not paid
    /// back yet. You're only fronting that money, so card paydown doesn't
    /// plan to pay it from the budget. (This month's charges are already
    /// left out of what's carried.)
    var businessOnCards: Cents {
        let cards = Set(creditCards.map(\.id))
        let charged = -businessTransactions
            .filter { $0.amount < 0 && cards.contains($0.accountId) && $0.date < currentMonth }
            .reduce(0) { $0 + $1.amount }
        return min(businessOwed, charged)
    }

    /// Everyday categories: the ones with limits you control day to day.
    var everydayCategories: [Category] {
        expenseCategories.filter { $0.group != "Bills" && $0.group != "Trips" && !$0.aimsForZero }
    }

    /// The most a limit is cut below usual in one month. Small steps stick;
    /// what's still over shows as over, so you can lower more by hand.
    static let maxMonthlyCut = 0.25

    /// Recommended limits for a given amount to spend: each everyday
    /// category starts at its usual (rounded up to $10), then flexible ones
    /// (shopping first, then dining, entertainment…) are trimmed, never more
    /// than 25%, until the total fits. Doesn't change anything.
    /// `from`: start from these limits (yours, in Plan) instead of what you
    /// usually spend; a category without one starts from its usual.
    func recommendedLimits(toSpend: Cents, from current: [String: Cents]? = nil,
                           cap: Double = maxMonthlyCut) -> [String: Cents] {
        // Money already spent this month can't be un-spent: a category's
        // limit starts at least there, and only the part above it is trimmed.
        var base: [String: Cents] = [:], floors: [String: Cents] = [:]
        for c in everydayCategories {
            let floor = spentFloor(c, in: currentMonth)
            let start = max(current?[c.id] ?? limitFromAverage(c) ?? 0, floor)
            if start > 0 { base[c.id] = start; floors[c.id] = floor }
        }
        let over = base.values.reduce(0, +) - toSpend
        guard over > 0 else { return base }
        let rooms = Dictionary(uniqueKeysWithValues: everydayCategories.compactMap { c -> (String, Double)? in
            base[c.id].map { (c.id, min(Double($0 - (floors[c.id] ?? 0)), Double($0) * max(0.1, flexibility(of: c)) * cap)) }
        })
        let totalRoom = rooms.values.reduce(0, +)
        guard totalRoom > 0 else { return base }
        let share = min(1, Double(over) / totalRoom)
        return base.reduce(into: [:]) { result, entry in
            let lowered = Double(entry.value) - (rooms[entry.key] ?? 0) * share
            result[entry.key] = max(floors[entry.key] ?? 0, max(1000, Int(lowered / 1000) * 1000))
        }
    }

    /// This month's spending so far, rounded up to $10; 0 for other months.
    func spentFloor(_ category: Category, in month: Date) -> Cents {
        guard month == currentMonth else { return 0 }
        let used = spent(category.id, in: month)
        return used > 0 ? Int((Double(used) / 1000).rounded(.up)) * 1000 : 0
    }

    /// When a recommendation is only that high because of this month's
    /// spending (Personal Care usually $0, $490 already spent), the standing
    /// limit to keep for next months instead: the one you have, else the
    /// usual, else none. Nil when the recommendation is a normal limit.
    func standingInstead(of recommended: Cents, for category: Category) -> Cents?? {
        let usual = limitFromAverage(category)
        guard recommended > (usual ?? 0), recommended <= spentFloor(category, in: currentMonth) else { return nil }
        return .some(category.limit ?? usual)
    }

    /// Sets every everyday limit to its recommendation for this month's plan.
    @discardableResult
    func setLimitsToPlan(_ month: Date) -> Cents {
        let recommended = recommendedLimits(toSpend: monthPlan(month).toSpend)
        if !isPlanningWindow(month) { keepOriginalPlan(for: month) }
        var plan = data.plan.flatMap { isInMonth($0.month, month) ? $0 : nil } ?? SavingsPlan(month: month, goal: 0, limits: [:])
        for category in everydayCategories {
            let value = recommended[category.id]
            if let value, let standing = standingInstead(of: value, for: category) {
                setLimit(category.id, standing)
                plan.limits[category.id] = value
            } else {
                setLimit(category.id, value)
                plan.limits[category.id] = nil
            }
        }
        data.plan = plan
        return monthPlan(month).limitsOverBy
    }

    @discardableResult
    func fitLimitsToPlan(_ month: Date, cap: Double = maxMonthlyCut) -> Cents {
        let over = monthPlan(month).limitsOverBy
        guard over > 0 else { return 0 }
        let candidates = expenseCategories.filter { $0.group != "Bills" && $0.group != "Trips" && !$0.aimsForZero }
            .compactMap { c -> (Category, Cents, Double)? in
                guard let l = c.limit, l > 0 else { return nil }
                let room = Double(l) * max(0.1, flexibility(of: c)) * cap
                return (c, l, room)
            }
        let totalRoom = candidates.reduce(0) { $0 + $1.2 }
        guard totalRoom > 0 else { return over }
        let share = min(1, Double(over) / totalRoom)
        for (category, limit, room) in candidates {
            let lowered = Int((Double(limit) - room * share) / 1000) * 1000
            setLimit(category.id, max(1000, lowered))
        }
        return monthPlan(month).limitsOverBy
    }
}
