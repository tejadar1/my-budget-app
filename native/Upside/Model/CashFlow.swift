import Foundation

/// Where a stretch of months' money came from and went: income on one
/// side; spending (by category), saving and what's left on the other.
/// Both sides add up to the same total.
struct CashFlow: Equatable {
    struct Flow: Identifiable, Equatable {
        enum Kind: Equatable { case income, shortfall, spending, saved, leftOver }
        var id: String
        var name: String
        var amount: Cents
        var kind: Kind
        var categoryId: String? = nil
    }
    var months: [Date]
    var income: Cents
    var spent: Cents
    var saved: Cents
    /// Left side: income, plus what came out of savings or onto cards when
    /// more went out than came in.
    var sources: [Flow]
    /// Right side: spending slices, saved & invested, left over.
    var uses: [Flow]
    var total: Cents { sources.reduce(0) { $0 + $1.amount } }
    /// Income minus spending and saving; below zero is a shortfall.
    var leftOver: Cents { income - spent - saved }
    var savingsRate: Double? { income > 0 ? Double(saved) / Double(income) : nil }
}

enum CashFlowPeriod: String, CaseIterable, Identifiable {
    case thisMonth, lastMonth, yearSoFar
    var id: String { rawValue }
    var label: String {
        switch self {
        case .thisMonth: return "This month"
        case .lastMonth: return "Last month"
        case .yearSoFar: return "This year"
        }
    }
}

extension BudgetStore {
    func months(for period: CashFlowPeriod) -> [Date] {
        switch period {
        case .thisMonth: return [currentMonth]
        case .lastMonth: return [month(-1, from: currentMonth)]
        case .yearSoFar: return yearReview(calendar.component(.year, from: currentMonth)).months
        }
    }

    /// Income → spending, saving and left over for these months. `top`
    /// spending slices keep it readable; the rest are "Everything else".
    func cashFlow(_ months: [Date], top: Int = 5) -> CashFlow {
        let income = months.reduce(0) { $0 + self.income(in: $1) }
        let spent = months.reduce(0) { $0 + totalSpent(in: $1, includeTrips: true) }
        // Money taken back out of savings isn't negative saving here: it's a source.
        let savedRaw = months.reduce(0) { $0 + savedAndInvested(in: $1) }
        let saved = max(0, savedRaw)
        var sources = [CashFlow.Flow(id: "income", name: "Income", amount: income, kind: .income)]
        let short = spent + saved - income
        if short > 0 {
            sources.append(.init(id: "short", name: "From savings or cards", amount: short, kind: .shortfall))
        }
        var uses = spendSlices(months: months, categories: categoryTotals(months), spent: spent, top: top)
            .map { CashFlow.Flow(id: $0.id, name: $0.name, amount: $0.amount, kind: .spending, categoryId: $0.categoryId) }
        if saved > 0 { uses.append(.init(id: "saved", name: "Saved & invested", amount: saved, kind: .saved)) }
        if short < 0 { uses.append(.init(id: "left", name: "Left over", amount: -short, kind: .leftOver)) }
        return CashFlow(months: months, income: income, spent: spent, saved: saved, sources: sources, uses: uses)
    }

    // MARK: - Bills calendar

    /// This month's bills by day of the month: paid ones on the day they
    /// were paid, the rest on the day they're expected.
    func billCalendar(_ month: Date? = nil) -> [Int: [Recurring]] {
        let month = month ?? currentMonth
        var days: [Int: [Recurring]] = [:]
        for bill in recurringCharges() {
            let date: Date? = bill.paidThisMonth ? bill.lastDate : bill.dueDate
            guard let date, isInMonth(date, month) else { continue }
            days[calendar.component(.day, from: date), default: []].append(bill)
        }
        return days
    }

    // MARK: - Net worth over time

    struct NetWorthPoint: Identifiable, Equatable {
        var month: Date
        var value: Cents
        /// Worked out from purchases and transfers, not seen at the bank.
        var estimated: Bool
        var id: Date { month }
    }

    /// Net worth at the end of each month, up to now. Months Upside saw at
    /// the bank use that; earlier ones go back from today's balances,
    /// undoing each account's transactions since. Investment growth isn't
    /// in transactions, so those months are estimates.
    func netWorthHistory(months count: Int = 12) -> [NetWorthPoint] {
        guard !data.accounts.isEmpty else { return [] }
        let accounts = visibleAccounts
        let ids = Set(accounts.map(\.id))
        let first = monthStart(data.transactions.filter { ids.contains($0.accountId) }.map(\.date).min() ?? now())
        let seen = data.netWorthByMonth ?? [:]
        let months = (0..<count).map { month(-$0, from: currentMonth) }.filter { $0 >= first }.reversed()
        return months.map { m in
            if m == currentMonth { return NetWorthPoint(month: m, value: netWorth, estimated: false) }
            if let value = seen[Self.monthKey(m)] { return NetWorthPoint(month: m, value: value, estimated: false) }
            let end = month(1, from: m)
            let since = data.transactions.filter { ids.contains($0.accountId) && $0.date >= end }
                .reduce(0) { $0 + $1.amount }
            return NetWorthPoint(month: m, value: netWorth - since, estimated: true)
        }
    }

    /// Keeps this month's net worth as the bank says it, for the history.
    func recordNetWorth() {
        guard !data.accounts.isEmpty else { return }
        var seen = data.netWorthByMonth ?? [:]
        seen[Self.monthKey(currentMonth)] = netWorth
        data.netWorthByMonth = seen
    }

    // MARK: - Notes

    func setNote(_ transactionId: String, _ note: String) {
        guard let i = data.transactions.firstIndex(where: { $0.id == transactionId }) else { return }
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let new = text.isEmpty ? nil : text
        if data.transactions[i].note != new { data.transactions[i].note = new }
    }

    // MARK: - Export

    /// Every transaction as a spreadsheet (CSV), newest first. A split
    /// purchase is one row per part. Stays on the phone until you share it.
    func exportCSV() -> String {
        var rows = [["Date", "Account", "Payee", "Amount", "Category", "Trip", "Owner", "Type", "Note"]]
        let day = DateFormatter()
        day.calendar = calendar
        day.timeZone = calendar.timeZone
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd"
        for t in data.transactions.sorted(by: { $0.date > $1.date }) {
            let acct = account(t.accountId)
            let type = t.isTransfer ? "Transfer" : t.isBusiness ? "Business" : t.amount > 0 ? "Money in" : "Spending"
            let trip = t.tripId.flatMap { id in data.trips.first { $0.id == id }?.name } ?? ""
            let owner = t.owner ?? acct?.owner
            let parts: [(Cents, String?, Owner?)] = t.splits.map { splits in
                splits.map { part in (part.amount, part.categoryId, part.owner ?? owner) }
            } ?? [(t.amount, t.categoryId, owner)]
            for (amount, categoryId, who) in parts {
                rows.append([day.string(from: t.date), acct?.fullName ?? "", t.payee,
                             Self.plainAmount(amount),
                             t.isTransfer ? "" : categoryId.flatMap { category($0)?.name } ?? "",
                             trip, who.map { people.name($0) } ?? "", type, t.note ?? ""])
            }
        }
        return rows.map { $0.map(Self.csvField).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    /// -1234.5 dollars as "-1234.50": no symbol or commas, so spreadsheets read it.
    static func plainAmount(_ cents: Cents) -> String {
        let sign = cents < 0 ? "-" : ""
        let a = abs(cents)
        return "\(sign)\(a / 100).\(String(format: "%02d", a % 100))"
    }

    static func csvField(_ text: String) -> String {
        guard text.contains(where: { ",\"\n\r".contains($0) }) else { return text }
        return "\"" + text.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
