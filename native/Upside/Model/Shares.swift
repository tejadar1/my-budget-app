import Foundation

/// Where take-home pay goes, as shares: each category, food eaten out
/// versus at home, and needs / wants / saved. Read-only: it uses the same
/// income and spending as Trends (`income(in:)`, `totalSpent(in:)`), so the
/// shares add up to the "% of what comes in" Trends already shows.
extension BudgetStore {
    enum SpendKind: String, Codable, CaseIterable { case need, want
        var label: String { self == .need ? "Need" : "Want" }
    }

    /// Everyday categories counted as needs unless you say otherwise.
    /// Bills are always needs; everything else is a want by default.
    static let needsByDefault: Set<String> = ["groceries", "gas", "commute", "kids", "pets", "personal"]

    func kind(of category: Category) -> SpendKind {
        if let set = data.categoryKinds?[category.id], let kind = SpendKind(rawValue: set) { return kind }
        if category.group == "Bills" { return .need }
        return Self.needsByDefault.contains(category.id) ? .need : .want
    }

    func setKind(_ kind: SpendKind, for categoryId: String) {
        var kinds = data.categoryKinds ?? [:]
        kinds[categoryId] = kind.rawValue
        data.categoryKinds = kinds
    }

    /// Each category's spending in `month`, grouped exactly as `totalSpent`
    /// (trips left out, refunds netted), so they add up to it.
    func categoryAmounts(in month: Date) -> [String: Cents] {
        Dictionary(grouping: spendingTransactions.filter { isInMonth($0.date, month) && !isTripSpending($0) },
                   by: { $0.categoryId ?? "" })
            .mapValues { max(0, -$0.reduce(0) { $0 + $1.amount }) }
            .filter { $0.value > 0 }
    }

    /// `amount` as a share of `income` (0…1); nil without income.
    static func share(_ amount: Cents, of income: Cents) -> Double? {
        income > 0 ? Double(amount) / Double(income) : nil
    }

    /// A category's share of take-home in `month`, and its usual share (the
    /// three months before), for the category page and Trends.
    func incomeShare(_ categoryId: String, in month: Date) -> (now: Double, usual: Double?)? {
        guard let now = Self.share(categoryAmounts(in: month)[categoryId] ?? 0, of: income(in: month)) else { return nil }
        let before = (1...3).map { self.month(-$0, from: month) }.filter { $0 >= firstFullMonth }
        let shares = before.compactMap { m in Self.share(categoryAmounts(in: m)[categoryId] ?? 0, of: income(in: m)) }
        return (now, shares.isEmpty ? nil : shares.reduce(0, +) / Double(shares.count))
    }

    /// Food: eating out against groceries. `out` is the share of food money
    /// spent eating out (0…1); nil with no food spending.
    struct FoodSplit: Equatable {
        var eatingOut: Cents
        var groceries: Cents
        var out: Double? { eatingOut + groceries > 0 ? Double(eatingOut) / Double(eatingOut + groceries) : nil }
    }

    func foodSplit(in month: Date) -> FoodSplit {
        let amounts = categoryAmounts(in: month)
        // Ordering in is food away from home too, as the BLS counts it.
        return FoodSplit(eatingOut: (amounts["dining"] ?? 0) + (amounts["delivery"] ?? 0), groceries: amounts["groceries"] ?? 0)
    }

    /// Needs, wants and saved (savings moved plus extra card paydown) for
    /// `month`, against the 50/30/20 guide.
    struct TakeHomeSplit: Equatable {
        var income: Cents
        var needs: Cents
        var wants: Cents
        var saved: Cents
        func share(_ amount: Cents) -> Double? { BudgetStore.share(amount, of: income) }
    }

    func takeHomeSplit(in month: Date) -> TakeHomeSplit {
        var needs = 0, wants = 0
        for (id, amount) in categoryAmounts(in: month) {
            if let c = category(id), kind(of: c) == .need { needs += amount } else { wants += amount }
        }
        return TakeHomeSplit(income: income(in: month), needs: needs, wants: wants,
                     saved: max(0, savedAndInvested(in: month)) + extraCardPayoff(in: month))
    }
}

/// Published figures shown next to your own (display only; never used in
/// any money rule). Each has its source.
enum Benchmarks {
    /// Share of food spending that's eating out: New York area 38.2%,
    /// US 38.1% (BLS Consumer Expenditure Survey, 2019–20).
    static let eatingOutShare = 0.38
    static let eatingOutSource = "New York area and US households, BLS 2019–20"
    /// The 50/30/20 guide: needs, wants, saved.
    static let guide = (needs: 0.5, wants: 0.3, saved: 0.2)
}
