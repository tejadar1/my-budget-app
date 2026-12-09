import Foundation

/// What happens to money you didn't spend: a category can roll it into
/// next month's limit, and last month's leftover overall can go to
/// savings or cards instead of quietly disappearing.
extension BudgetStore {
    /// What a rolling category carries into `month` from the month before:
    /// last month's limit (its own rollover included) minus what was spent.
    /// Overspending doesn't carry; Cover handles that.
    func rolledIn(_ category: Category, to month: Date, depth: Int = 0) -> Cents {
        guard let since = category.rolloverSince, depth < 24 else { return 0 }
        let previous = self.month(-1, from: month)
        guard previous >= monthStart(since), let planned = plannedLimit(category, in: previous) else { return 0 }
        let available = planned + rolledIn(category, to: previous, depth: depth + 1)
        return max(0, available - spent(category.id, in: previous))
    }

    func setRollover(_ categoryId: String, _ on: Bool) {
        guard let i = data.categories.firstIndex(where: { $0.id == categoryId }) else { return }
        data.categories[i].rolloverSince = on ? currentMonth : nil
    }

    /// Last month's unspent everyday money not already rolled into a
    /// category, while you haven't decided what to do with it. Nil when
    /// there's nothing (under $10) or it's handled.
    func unspentLastMonth() -> (month: Date, amount: Cents)? {
        let previous = month(-1, from: currentMonth)
        guard previous >= firstFullMonth, !(data.leftoverDone ?? []).contains(Self.monthKey(previous)) else { return nil }
        let left = monthPlan(previous).leftToSpend - monthPlan(currentMonth).rolledIn
        return left >= 1_000 ? (previous, left / 100 * 100) : nil
    }

    enum LeftoverChoice { case savings, cards, keep }

    /// Puts last month's unspent money toward savings or cards this month
    /// (raising this month's targets), or keeps it as spending money.
    func useUnspent(_ amount: Cents, for month: Date, as choice: LeftoverChoice) {
        var plan = data.plan.flatMap { isInMonth($0.month, currentMonth) ? $0 : nil }
            ?? SavingsPlan(month: currentMonth, goal: 0, limits: [:])
        switch choice {
        case .savings: plan.goal += amount
        case .cards: plan.cardExtra = (plan.cardExtra ?? 0) + amount
        case .keep: break
        }
        if choice != .keep { plan.carriedIn = (plan.carriedIn ?? 0) + amount }
        var updated = data
        if choice != .keep { updated.plan = plan }
        updated.leftoverDone = (data.leftoverDone ?? []) + [Self.monthKey(month)]
        data = updated
    }

    /// Wraps up last month's leftover: the part this month's overspending
    /// needs counts toward this month (it's still in checking, so this
    /// month's "over" shrinks by it), and the rest goes where you chose.
    func useLeftover(_ check: CheckIn, as choice: LeftoverChoice) {
        let cover = min(check.unspent, check.overThisMonth)
        let free = check.unspent - cover
        var plan = data.plan.flatMap { isInMonth($0.month, currentMonth) ? $0 : nil }
            ?? SavingsPlan(month: currentMonth, goal: 0, limits: [:])
        var carried = cover
        switch choice {
        case .savings: plan.goal += free; carried += free
        case .cards: plan.cardExtra = (plan.cardExtra ?? 0) + free; carried += free
        case .keep: break
        }
        var updated = data
        if carried > 0 {
            plan.carriedIn = (plan.carriedIn ?? 0) + carried
            updated.plan = plan
        }
        updated.leftoverDone = (data.leftoverDone ?? []) + [Self.monthKey(check.month)]
        data = updated
    }

    static func monthKey(_ month: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month], from: month)
        return String(format: "%04d-%02d", c.year ?? 0, c.month ?? 0)
    }
}

/// The month-end check-in: what the plan said versus what happened, so
/// money that wasn't moved doesn't quietly disappear.
extension BudgetStore {
    struct CheckIn {
        var month: Date
        /// Planned savings that weren't moved (0 = on plan or asked already).
        var savingsShort: Cents
        /// Savings, cards, trips or goals that paid for last month's
        /// overspending (Over the plan), still to make up or let go. That
        /// money was spent, so making it up comes out of this month's
        /// spending money. One decision for all of them.
        var used: [PlanPriority: Cents] = [:]
        var usedTotal: Cents { used.values.reduce(0, +) }
        var savingsUsed: Cents { used[.savings] ?? 0 }
        /// Planned card paydown that wasn't paid.
        var cardsShort: Cents
        /// Everyday money left unspent.
        var unspent: Cents
        /// Spent more than there was to spend; it came out of checking or savings.
        var overspent: Cents = 0
        /// How far this month is already over. Last month's leftover is
        /// still in checking, so it's covering that first.
        var overThisMonth: Cents = 0
        /// Categories that keep going over their limit.
        var repeats: [RepeatOverrun] = []
        /// Leftover that's free to give a job once this month's overspending
        /// is covered (0 when it all went there).
        var unspentFree: Cents {
            let free = unspent - overThisMonth
            return free >= 1_000 ? free / 100 * 100 : 0
        }
        var isEmpty: Bool { decisions == 0 }
        /// What's left to decide. Budget, Start the month and Wrap up all
        /// count it here, so they can't disagree.
        var decisions: Int {
            [savingsShort, usedTotal, cardsShort, unspent, overspent].filter { $0 > 0 }.count + repeats.count
        }
    }

    enum CheckInItem: String { case savings, savingsUsed, cards, overspent, used }

    /// Last month's check-in, while anything is still to decide. Leftover
    /// money and savings that weren't moved aren't decisions here: they're
    /// already saved (income − spent), and a nudge offers to move them
    /// (`leftoverNudge`). See MONEY-MODEL.md, "Measure vs. plan".
    func monthCheckIn() -> CheckIn? { monthCheckIn(includingLeftover: false) }

    func monthCheckIn(includingLeftover: Bool) -> CheckIn? {
        let previous = month(-1, from: currentMonth)
        guard previous >= firstFullMonth else { return nil }
        let plan = monthPlan(previous)
        let done = Set(data.leftoverDone ?? [])
        let key = Self.monthKey(previous)
        func short(_ planned: Cents, _ actual: Cents, _ item: CheckInItem) -> Cents {
            guard !done.contains("\(key):\(item.rawValue)") else { return 0 }
            let gap = planned - max(0, actual)
            return gap >= 1_000 ? gap / 100 * 100 : 0
        }
        // What paid for overspending, per source: for savings and cards, the
        // part that wasn't moved anyway; trips and goals, all of it.
        var used: [PlanPriority: Cents] = [:]
        if !done.contains("\(key):\(CheckInItem.used.rawValue)") && !done.contains("\(key):\(CheckInItem.savingsUsed.rawValue)") {
            let s = cut(.savings, in: previous)
            used[.savings] = min(s, max(0, plan.savings + s - max(0, savedAndInvested(in: previous))))
            let c = cut(.cards, in: previous)
            used[.cards] = min(c, max(0, plan.cardPaydown + c - max(0, extraCardPayoff(in: previous))))
            used[.trips] = cut(.trips, in: previous)
            used[.goals] = cut(.goals, in: previous)
            used = used.compactMapValues { $0 >= 1_000 ? $0 / 100 * 100 : nil }
        }
        let checkIn = CheckIn(
            month: previous,
            savingsShort: includingLeftover ? short(plan.savings, savedAndInvested(in: previous), .savings) : 0,
            used: used,
            cardsShort: short(plan.cardPaydown, extraCardPayoff(in: previous), .cards),
            unspent: includingLeftover ? unspentLastMonth()?.amount ?? 0 : 0,
            overspent: done.contains("\(key):overspent") || plan.leftToSpend > -1_000 ? 0 : -plan.leftToSpend / 100 * 100,
            overThisMonth: max(0, -monthPlan(currentMonth).leftToSpend),
            repeats: repeatOverruns())
        return checkIn.isEmpty ? nil : checkIn
    }

    /// Catch up this month: the shortfall is still in checking from last
    /// month, so it's added to this month's target (and carried in, so this
    /// month's spending money stays put).
    func catchUp(_ item: CheckInItem, _ amount: Cents, for month: Date) {
        var plan = data.plan.flatMap { isInMonth($0.month, currentMonth) ? $0 : nil }
            ?? SavingsPlan(month: currentMonth, goal: 0, limits: [:])
        switch item {
        case .savings, .savingsUsed: plan.goal += amount
        case .cards: plan.cardExtra = (plan.cardExtra ?? 0) + amount
        case .overspent, .used: return letGo(item, for: month)
        }
        // Unmoved savings or card money is still in checking from last month,
        // so it's carried in and spending money stays put. Savings that paid
        // for overspending was spent: making it up comes out of this month.
        if item != .savingsUsed { plan.carriedIn = (plan.carriedIn ?? 0) + amount }
        var updated = data
        updated.plan = plan
        updated.leftoverDone = (data.leftoverDone ?? []) + ["\(Self.monthKey(month)):\(item.rawValue)"]
        data = updated
    }

    /// Pays last month's overspending back out of this month, or spread
    /// over `months` months: each month's spending money is its share less,
    /// so overspending can't build up (as card debt or a shrinking savings).
    func payBackOverspending(_ amount: Cents, over months: Int = 1, for month: Date) {
        let key = Self.monthKey(month)
        var updated = data
        updated.paybacks = (data.paybacks ?? []).filter { $0.id != key }
            + [Payback(id: key, start: currentMonth, total: amount, months: max(1, months))]
        updated.leftoverDone = (data.leftoverDone ?? []) + ["\(key):\(CheckInItem.overspent.rawValue)"]
        data = updated
    }

    /// Overspending paid back out of `month`, from every payback running then.
    func paybackDue(in month: Date) -> Cents {
        (data.paybacks ?? []).reduce(0) { total, p in
            let start = self.month(0, from: p.start)
            let index = calendar.dateComponents([.month], from: start, to: self.month(0, from: month)).month ?? -1
            return total + p.share(index)
        }
    }

    /// The paybacks running in `month`, with which share it is ("2 of 3").
    func paybacks(in month: Date) -> [(payback: Payback, index: Int)] {
        (data.paybacks ?? []).compactMap { p in
            let index = calendar.dateComponents([.month], from: self.month(0, from: p.start), to: self.month(0, from: month)).month ?? -1
            return p.share(index) > 0 ? (p, index) : nil
        }
    }

    /// A pay-back bigger than this share of a month's spending money is
    /// offered spread out, so one bad month doesn't leave the next with nothing.
    static let paybackShareOfMonth = 0.2

    /// How many months to spread `amount` over so each share stays under
    /// a fifth of `toSpend` (1 when it already does; at most 6).
    static func paybackMonths(_ amount: Cents, toSpend: Cents) -> Int {
        guard toSpend > 0 else { return 6 }
        let cap = Double(toSpend) * paybackShareOfMonth
        return min(6, max(1, Int((Double(amount) / cap).rounded(.up))))
    }

    /// How much the credit cards grew in `month` (charged more than paid):
    /// overspending that went on a card rather than out of savings.
    func cardsGrew(in month: Date) -> Cents {
        creditCards.reduce(0) { total, card in
            let m = cardMonth(card, month)
            return total + max(0, m.charged - m.paid)
        }
    }

    /// Make up what paid for last month's overspending: each source gets
    /// its amount back this month, out of this month's spending money (it
    /// was spent, so nothing is carried in).
    func makeUpUsed(_ check: CheckIn) {
        var plan = data.plan.flatMap { isInMonth($0.month, currentMonth) ? $0 : nil }
            ?? SavingsPlan(month: currentMonth, goal: 0, limits: [:])
        for (source, amount) in check.used {
            switch source {
            case .savings: plan.goal += amount
            case .cards: plan.cardExtra = (plan.cardExtra ?? 0) + amount
            case .trips: plan.tripsExtra = (plan.tripsExtra ?? 0) + amount
            case .goals: plan.goalsExtra = (plan.goalsExtra ?? 0) + amount
            case .room: break
            }
        }
        var updated = data
        updated.plan = plan
        updated.leftoverDone = (data.leftoverDone ?? []) + ["\(Self.monthKey(check.month)):\(CheckInItem.used.rawValue)"]
        data = updated
    }

    /// Let it go: don't ask about this one again.
    func letGo(_ item: CheckInItem, for month: Date) {
        data.leftoverDone = (data.leftoverDone ?? []) + ["\(Self.monthKey(month)):\(item.rawValue)"]
    }
}

// MARK: - Move last month's leftover to savings

extension BudgetStore {
    /// Last month's money still sitting in checking: everyday money left
    /// unspent and planned savings that weren't moved. It already counts as
    /// saved; moving it keeps it that way ("give every dollar a job"). The
    /// part this month's overspending needs stays to cover it.
    struct LeftoverNudge: Equatable {
        var month: Date
        /// Free to move: unspent after this month's overspending, plus
        /// savings not moved.
        var toMove: Cents
        /// Last month's leftover already paying for this month's overspending.
        var covering: Cents
    }

    func leftoverNudge() -> LeftoverNudge? {
        guard let check = monthCheckIn(includingLeftover: true), check.unspent > 0 || check.savingsShort > 0 else { return nil }
        let covering = min(check.unspent, check.overThisMonth)
        // Exactly what moving adds to this month's savings.
        let toMove = max(0, check.unspent - covering) + check.savingsShort
        guard toMove >= 1_000 || covering > 0 else { return nil }
        return LeftoverNudge(month: check.month, toMove: toMove, covering: covering)
    }

    /// Adds it to this month's savings target (it's last month's money, so
    /// spending money stays the same); any part covering this month's
    /// overspending keeps doing that.
    func moveLeftoverToSavings() {
        guard let check = monthCheckIn(includingLeftover: true) else { return }
        if check.unspent > 0 { useLeftover(check, as: .savings) }
        if check.savingsShort > 0 { catchUp(.savings, check.savingsShort, for: check.month) }
    }

    /// Leaves it in checking (it still counts as saved); any part covering
    /// this month's overspending keeps doing that. Not asked again.
    func leaveLeftoverInChecking() {
        guard let check = monthCheckIn(includingLeftover: true) else { return }
        if check.unspent > 0 { useLeftover(check, as: .keep) }
        if check.savingsShort > 0 { letGo(.savings, for: check.month) }
    }
}
