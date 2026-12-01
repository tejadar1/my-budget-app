import Foundation

/// A category that went past its limit month after month. Paying back each
/// month's overspending treats the symptom; this asks about the cause. When
/// the budget is tight (last month ended over, or there's no room), the
/// answer is to bring the spending back down, not to raise the limit.
struct RepeatOverrun: Identifiable, Equatable {
    var category: Category
    /// Finished months in a row it went over (2 or 3).
    var months: Int
    /// What it actually ran in those months, on average.
    var usualSpent: Cents
    /// Its limit now.
    var limit: Cents
    /// Whether raising the limit to what it really costs fits this month's plan.
    var raiseFits: Bool
    /// A step on the way down (halfway), when it fits and the gap is $50+.
    var easeTo: Cents?
    var id: String { category.id }
    var overBy: Cents { max(0, usualSpent - limit) }
    /// The limit as a weekly amount, to make cutting back concrete.
    var perWeek: Cents { limit * 7 / 30 }
}

extension BudgetStore {
    /// Everyday categories over their limit in each of the last 2–3 finished
    /// months, not yet answered for last month's wrap-up.
    func repeatOverruns() -> [RepeatOverrun] {
        let this = currentMonth
        let key = Self.monthKey(month(-1, from: this))
        let done = Set(data.leftoverDone ?? [])
        return everydayCategories.compactMap { c in
            guard !done.contains("\(key):repeat:\(c.id)"),
                  let now = plannedLimit(c, in: this), now > 0 else { return nil }
            var streak = 0, spentTotal = 0
            for back in 1...3 {
                let m = month(-back, from: this)
                guard m >= firstFullMonth, let allowed = limit(c, in: m), allowed > 0 else { break }
                let used = spent(c.id, in: m)
                guard used > allowed else { break }
                streak += 1
                spentTotal += used
            }
            guard streak >= 2 else { return nil }
            let usual = Int((Double(spentTotal / streak) / 1000).rounded(.up)) * 1000
            guard usual > now else { return nil }
            let half = Int((Double(now + (usual - now) / 2) / 1000).rounded(.up)) * 1000
            let ease = usual - now >= 5_000 && limitOver(c.id, to: half, in: this) == 0 ? half : nil
            return RepeatOverrun(category: c, months: streak, usualSpent: usual, limit: now,
                                 raiseFits: limitOver(c.id, to: usual, in: this) == 0, easeTo: ease)
        }
        .sorted { $0.overBy > $1.overBy }
    }

    /// Whether to recommend bringing it down: last month ended over, or a
    /// higher limit doesn't fit.
    func shouldCutBack(_ overrun: RepeatOverrun) -> Bool {
        monthPlan(month(-1, from: currentMonth)).leftToSpend < 0 || !overrun.raiseFits
    }

    /// Answered: keep the limit and cut back, ease down this month, or raise it.
    enum OverrunAnswer { case cutBack, easeDown, raise }

    func answerRepeatOverrun(_ overrun: RepeatOverrun, _ answer: OverrunAnswer) {
        switch answer {
        case .cutBack: break
        case .easeDown:
            if let ease = overrun.easeTo {
                adjustLimit(overrun.category.id, to: ease, thisMonthOnly: true, in: currentMonth)
            }
        case .raise:
            adjustLimit(overrun.category.id, to: overrun.usualSpent, thisMonthOnly: false, in: currentMonth)
        }
        let key = Self.monthKey(month(-1, from: currentMonth))
        data.leftoverDone = (data.leftoverDone ?? []) + ["\(key):repeat:\(overrun.category.id)"]
    }
}
