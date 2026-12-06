import Foundation

/// Money set aside each month for something besides trips, like a sinking
/// fund: an emergency fund, a yearly or quarterly bill, or a big purchase.
struct Goal: Identifiable, Codable, Equatable {
    enum Kind: String, Codable, CaseIterable, Identifiable {
        case emergency, bill, purchase
        var id: String { rawValue }
        var label: String {
            switch self {
            case .emergency: return "Emergency fund"
            case .bill: return "Yearly or quarterly bill"
            case .purchase: return "Big purchase or project"
            }
        }
        var symbol: String {
            switch self {
            case .emergency: return "lifepreserver.fill"
            case .bill: return "calendar.badge.clock"
            case .purchase: return "house.fill"
            }
        }
    }

    var id: String
    var name: String
    var kind: Kind
    /// How much to have. For an emergency fund, set from months of essentials.
    var target: Cents
    /// What's saved toward it, when not following a linked account.
    var saved: Cents = 0
    /// A savings account whose balance is the goal's progress.
    var accountId: String? = nil
    /// When it's needed (a bill's due date, a purchase date). Nil = no deadline.
    var due: Date? = nil
    /// For a bill: it comes back every 3 or 12 months.
    var repeatsMonths: Int? = nil
    /// For a bill: its category. The goal saves for it, so the plan doesn't
    /// also hold back the category's usual each month.
    var categoryId: String? = nil
    /// For a goal without a date: how much to put in each month.
    var monthly: Cents? = nil
    /// For a goal you track by hand: months before this were already
    /// added to `saved` (the plan took them off the top, so they count).
    var creditedThrough: Date? = nil
}

extension BudgetStore {
    var goals: [Goal] { data.goals ?? [] }

    /// Bill categories a goal saves for.
    var goalFundedCategories: Set<String> {
        Set(goals.filter { $0.kind == .bill }.compactMap(\.categoryId))
    }

    /// Savings or investing accounts a goal or the trip fund follows; money
    /// there is for that, not regular savings.
    var earmarkedAccounts: Set<String> {
        Set(goals.compactMap(\.accountId) + [data.tripFund?.accountId].compactMap { $0 })
    }

    func goalSaved(_ goal: Goal) -> Cents {
        goal.accountId.flatMap { id in data.accounts.first { $0.id == id }?.balance } ?? goal.saved
    }

    /// What the goal needs each month: what's left spread over the months
    /// until it's due (this month included), or your own monthly amount.
    func goalMonthly(_ goal: Goal) -> Cents { goalMonthly(goal, in: currentMonth) }

    func goalMonthly(_ goal: Goal, in month: Date) -> Cents {
        let left = max(0, goal.target - goalSaved(goal))
        guard left > 0 else { return 0 }
        if let due = goal.due {
            let months = max(1, (calendar.dateComponents([.month], from: month, to: monthStart(due)).month ?? 0) + 1)
            return (left + months - 1) / months
        }
        return min(left, goal.monthly ?? left)
    }

    /// At each new month, goals you track by hand get what the plan set
    /// aside for them in the months since (linked accounts track themselves).
    /// A month that paid for overspending with goals puts that much less in:
    /// goals without a date first, then the one due last.
    func creditGoals() {
        var list = goals
        var changed = false
        let byHand = list.indices.filter { list[$0].accountId == nil }
        let order = byHand.sorted { a, b in
            switch (list[a].due, list[b].due) {
            case (nil, nil): return a < b
            case (nil, _): return true
            case (_, nil): return false
            case let (x?, y?): return x > y
            }
        }
        var month = byHand.map { monthStart(list[$0].creditedThrough ?? currentMonth) }.min() ?? currentMonth
        while month < currentMonth {
            var cutLeft = cut(.goals, in: month)
            // Goals money made up this month (it paid for last month's
            // overspending) goes back to the goals in the same order.
            var extraLeft = plan(for: month)?.goalsExtra ?? 0
            for i in order where monthStart(list[i].creditedThrough ?? currentMonth) <= month {
                let credit = goalMonthly(list[i], in: month)
                let take = min(cutLeft, credit)
                cutLeft -= take
                let room = max(0, list[i].target - (list[i].saved + credit - take))
                let back = min(extraLeft, room)
                extraLeft -= back
                list[i].saved = min(list[i].target, list[i].saved + credit - take + back)
                changed = true
            }
            month = self.month(1, from: month)
        }
        for i in byHand where list[i].creditedThrough.map(monthStart) != currentMonth {
            list[i].creditedThrough = currentMonth
            changed = true
        }
        if changed { data.goals = list }
    }

    /// Everything goals take off the top this month.
    /// Earlier months: what it was while that month was current.
    func goalsSetAside(in month: Date) -> Cents {
        guard month >= currentMonth else { return data.monthSnapshots?[Self.monthKey(month)]?.goals ?? 0 }
        return goals.reduce(0) { $0 + goalMonthly($1) }
    }

    /// Keeps this month's savings, card paydown and goals as they stand.
    /// Runs when Upside opens and when the plan or a goal changes.
    func recordMonthSnapshot() {
        let key = Self.monthKey(currentMonth)
        let snapshot = MonthSnapshot(savings: data.priorities?.savings ?? 0,
                                     cardPaydown: data.priorities?.cardPaydown ?? 0,
                                     goals: goalsSetAside(in: currentMonth),
                                     trips: tripSetAside(in: currentMonth))
        guard data.monthSnapshots?[key] != snapshot else { return }
        var all = data.monthSnapshots ?? [:]
        all[key] = snapshot
        for old in all.keys.sorted().dropLast(13) { all[old] = nil }
        data.monthSnapshots = all
    }

    /// Essentials for a month: usual bills plus usual everyday spending.
    var monthlyEssentials: Cents {
        let month = currentMonth
        let bills = billCategoryIds.compactMap { averageSpent($0, before: month) }.reduce(0, +)
        let everyday = everydayCategories.compactMap { averageSpent($0.id, before: month) }.reduce(0, +)
        return bills + everyday
    }

    /// How many months of essentials an emergency fund covers.
    func monthsCovered(_ goal: Goal) -> Double? {
        let essentials = monthlyEssentials
        guard essentials > 0 else { return nil }
        return Double(goalSaved(goal)) / Double(essentials)
    }

    func saveGoal(_ goal: Goal) {
        var goal = goal
        if goal.creditedThrough == nil { goal.creditedThrough = currentMonth }
        var list = goals
        if let i = list.firstIndex(where: { $0.id == goal.id }) { list[i] = goal } else { list.append(goal) }
        data.goals = list
        recordMonthSnapshot()
    }

    func deleteGoal(_ id: String) {
        data.goals = goals.filter { $0.id != id }
        recordMonthSnapshot()
    }

    /// A bill paid: the fund starts over for the next one.
    func goalUsed(_ id: String) {
        guard var goal = goals.first(where: { $0.id == id }) else { return }
        goal.saved = 0
        if let due = goal.due, let months = goal.repeatsMonths {
            goal.due = calendar.date(byAdding: .month, value: months, to: due)
        }
        saveGoal(goal)
    }

    /// Puts money toward a goal you track by hand.
    func addToGoal(_ id: String, _ amount: Cents) {
        guard var goal = goals.first(where: { $0.id == id }), goal.accountId == nil else { return }
        goal.saved += amount
        saveGoal(goal)
    }
}
