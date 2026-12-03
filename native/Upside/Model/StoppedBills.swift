import Foundation

/// A bill you stopped: cancelled, paid off, or simply over. From `from`
/// on it isn't expected, and its category stops counting it in its usual,
/// so the money is spending money again right away, not three months
/// later when the average catches up. If it charges again, it's back.
struct StoppedBill: Codable, Equatable, Identifiable {
    /// The bill's id: a payee key, or "key|price" for one of a store's prices.
    var id: String
    var name: String
    var categoryId: String?
    var amount: Cents
    /// The first month it no longer counts.
    var from: Date
}

extension BudgetStore {
    /// Stopped bills that haven't charged again since.
    var stoppedBills: [StoppedBill] {
        (data.stoppedBills ?? []).filter { stop in
            !spendingTransactions.contains { $0.amount < 0 && $0.date >= stop.from && Self.charge($0, isFor: stop.id) }
        }
    }

    /// Whether `bill` is stopped as of `month`.
    func isStopped(_ id: String, in month: Date) -> Bool {
        stoppedBills.contains { $0.id == id && $0.from <= month }
    }

    /// Stops a bill. `afterThisMonth`: it still charges once more this
    /// month (or was already paid), so it counts through this month.
    func stopBill(_ bill: Recurring, afterThisMonth: Bool) {
        stopBill(bill, lastPayment: afterThisMonth || bill.paidThisMonth ? currentMonth : nil)
    }

    /// Stops a bill after its last payment in `lastPayment` (a month), or
    /// from this month when nil (it already stopped).
    func stopBill(_ bill: Recurring, lastPayment: Date?) {
        let from = lastPayment.map { month(1, from: monthStart($0)) } ?? currentMonth
        var stops = (data.stoppedBills ?? []).filter { $0.id != bill.id }
        stops.append(StoppedBill(id: bill.id, name: bill.name, categoryId: bill.categoryId,
                                 amount: bill.amount, from: from))
        data.stoppedBills = stops
    }

    func restartBill(_ id: String) {
        data.stoppedBills = (data.stoppedBills ?? []).filter { $0.id != id }
        if data.stoppedBills?.isEmpty == true { data.stoppedBills = nil }
    }

    /// What stopped bills added to a category's usual (its 3-month
    /// average) before `month`, so the usual can leave them out.
    func stoppedShare(_ categoryId: String, before month: Date, keeping known: [Recurring]? = nil) -> Cents {
        stoppedIn(categoryId, before: month, keeping: known).reduce(0) { $0 + $1.share }
    }

    /// The stopped bills in a category's usual, each with what it added.
    /// Found by its charges in this category, whatever category the bill
    /// was in when it was stopped (a payment re-sorted from Loans to Car
    /// payment still leaves Car payment's usual).
    /// A payment counts as the stopped bill's when it's in this category and
    /// from the same payee at any price, or the same company under another
    /// wording ("ACME BANK AUTO" for "Acme Bank"), unless a bill still
    /// running in the category is from that company too.
    func stoppedIn(_ categoryId: String, before month: Date,
                   keeping known: [Recurring]? = nil) -> [(stop: StoppedBill, share: Cents)] {
        let stops = stoppedBills.filter { $0.from <= month }
        guard !stops.isEmpty else { return [] }
        // Without the running bills at hand (a quick usual), match by payee
        // only; another wording of the same company needs them, so it can't
        // take a running bill's payments.
        let running = (known ?? []).filter { $0.categoryId == categoryId }
        let runningCompanies = Set(running.compactMap { Self.companyWord($0.name) })
        return stops.compactMap { stop in
            let key = String(stop.id.split(separator: "|").first ?? "")
            let company = known == nil ? nil
                : Self.companyWord(stop.name).flatMap { runningCompanies.contains($0) ? nil : $0 }
            let txns = spendingTransactions.filter { t in
                guard t.categoryId == categoryId, !running.contains(where: { Self.charge(t, isFor: $0.id) }) else { return false }
                // One price of a store that bills several things (Apple: iCloud
                // and Apple One): without the running bills at hand to set the
                // others aside, only that price is the stopped bill's.
                if known == nil && stop.id.contains("|") { return Self.charge(t, isFor: stop.id) }
                if Self.payeeKey(t.payee) == key { return true }
                return company != nil && Self.companyWord(t.payee) == company && Self.aboutTheSame(-t.amount, stop.amount)
            }
            let share = max(0, -(perAccountAverage(txns, before: month) ?? 0))
            guard share > 0 || stop.categoryId == categoryId else { return nil }
            return (stop, share)
        }
    }

    /// Whether a transaction is a charge for the bill `id` ("key" or "key|price").
    static func charge(_ t: Transaction, isFor id: String) -> Bool {
        let parts = id.split(separator: "|", maxSplits: 1).map(String.init)
        guard payeeKey(t.payee) == parts[0] else { return false }
        guard parts.count == 2, let price = Int(parts[1]) else { return true }
        return -t.amount / 100 == price
    }

    /// When a bill set to stop later makes its last payment ("March"), if one is set.
    func lastPayment(_ id: String) -> Date? {
        stoppedBills.first { $0.id == id && $0.from > currentMonth }.map { month(-1, from: $0.from) }
    }

    // MARK: - Bills that didn't come

    /// Regular bills with no charge for six weeks (they come about monthly):
    /// maybe they ended. Each asks once a month until you answer.
    func missedBills() -> [Recurring] {
        let today = now()
        let kept = Set(data.billsKept ?? [])
        return recurringCharges(activeWithin: 75).filter { bill in
            !bill.paidThisMonth && today.timeIntervalSince(bill.lastDate) >= 42 * 86_400
                && !kept.contains(keptKey(bill.id))
        }
    }

    /// "It ended": stops it from this month. "Not yet": keeps expecting it,
    /// and asks again next month if it still hasn't come.
    func answerMissedBill(_ bill: Recurring, ended: Bool) {
        if ended {
            stopBill(bill, lastPayment: nil)
        } else {
            let key = keptKey(bill.id)
            data.billsKept = Array(Set(data.billsKept ?? []).union([key])).sorted()
        }
    }

    private func keptKey(_ id: String) -> String { "\(Self.monthKey(currentMonth)):\(id)" }
}
