import Foundation

/// Bills Upside isn't sure about, asked once in Needs attention:
/// - about monthly from the same payee at a regular time, outside a Bills
///   category, with amounts too different for Upside to call it a bill on
///   its own (a utility filed under Home, rent by Zelle);
/// - every 3, 6 or 12 months at about the same amount (a quarterly water
///   bill, a yearly premium), offered money set aside each month.
/// Nothing changes until you answer; "No" only remembers the answer.
struct BillQuestion: Identifiable, Equatable {
    enum Kind: Equatable { case monthly, every(months: Int) }
    var id: String
    var key: String
    var name: String
    var kind: Kind
    /// Its typical charge (the middle one).
    var amount: Cents
    var lastDate: Date
    var categoryId: String?
    /// For every-few-months: what to set aside each month.
    var monthly: Cents { if case .every(let m) = kind { return (amount + m - 1) / m } else { return amount } }
}

extension BudgetStore {
    /// Everyday places visited often enough to look regular, but never bills.
    static let neverBills: Set<String> = ["groceries", "dining", "delivery", "gas", "coffee", "shopping"]

    func billQuestions() -> [BillQuestion] {
        let today = now()
        let answered = Set(data.billQuestionsAnswered ?? [])
        let known = Set(recurringCharges().map { Self.storeKey($0.id) })
        let dismissed = Set(data.notRecurring ?? [])
        let stopped = Set(stoppedBills.map { Self.storeKey($0.id) })
        let goalNames = Set(goals.map { $0.name.lowercased() })
        let since = month(-13, from: currentMonth)
        let charges = spendingTransactions.filter {
            $0.amount < 0 && $0.tripId == nil && !$0.id.contains("#") && $0.date >= since && $0.date <= today
        }
        var questions: [BillQuestion] = []
        for (key, list) in Dictionary(grouping: charges, by: { Self.payeeKey($0.payee) }) {
            guard !key.isEmpty, !known.contains(key), !dismissed.contains(key), !stopped.contains(key) else { continue }
            let sorted = list.sorted { $0.date < $1.date }
            // Groceries, dining and the like are never asked about, however regular.
            guard let last = sorted.last, !Self.neverBills.contains(last.categoryId ?? "") else { continue }
            let amounts = sorted.map { -$0.amount }
            let median = amounts.sorted()[amounts.count / 2]
            if let months = periodicInterval(sorted), median >= 2_000,
               amounts.allSatisfy({ abs($0 - median) * 100 <= median * 15 }),
               today.timeIntervalSince(last.date) <= Double(months * 31 + 30) * 86_400,
               !goalNames.contains(Merchant.clean(last.payee).lowercased()) {
                let id = "every:\(key)"
                if !answered.contains(id) {
                    questions.append(BillQuestion(id: id, key: key, name: last.payee, kind: .every(months: months),
                                                  amount: median, lastDate: last.date, categoryId: last.categoryId))
                }
                continue
            }
            // About monthly, at a regular time, outside Bills and the everyday
            // stores, looked at over the same six months Upside finds bills in,
            // so a Yes makes it one.
            let recent = sorted.filter { $0.date >= month(-6, from: currentMonth) }
            let months = Set(recent.map { monthStart($0.date) })
            let days = recent.map { calendar.component(.day, from: $0.date) }
            guard months.count >= 2, recent.count <= months.count + 1, median >= 1_500,
                  (days.max() ?? 0) - (days.min() ?? 0) <= 10,
                  today.timeIntervalSince(last.date) <= 45 * 86_400,
                  category(last.categoryId)?.group != "Bills" else { continue }
            let id = "monthly:\(key)"
            if !answered.contains(id) {
                questions.append(BillQuestion(id: id, key: key, name: last.payee, kind: .monthly,
                                              amount: median, lastDate: last.date, categoryId: last.categoryId))
            }
        }
        return questions.sorted { $0.amount > $1.amount }
    }

    /// 3, 6 or 12 when every gap between charges is that many months (±12 days).
    private func periodicInterval(_ sorted: [Transaction]) -> Int? {
        guard sorted.count >= 2 else { return nil }
        let gaps = zip(sorted, sorted.dropFirst()).map { $1.date.timeIntervalSince($0.date) / 86_400 }
        for months in [3, 6, 12] {
            let days = Double(months) * 30.44
            if gaps.allSatisfy({ abs($0 - days) <= 12 }) { return months }
        }
        return nil
    }

    /// Yes, a monthly bill: its purchases move into `categoryId` (a Bills
    /// category), and new ones follow, so Upside counts it as a bill.
    /// `nil`: not a bill; only the answer is remembered.
    func answerBillQuestion(_ question: BillQuestion, asBillIn categoryId: String?) {
        if let categoryId {
            restoreRecurring(question.key)
            let ids = data.transactions.filter { Self.payeeKey($0.payee) == question.key && $0.amount < 0 }.map(\.id)
            for (n, id) in ids.enumerated() { categorize(id, as: categoryId, remember: n == ids.count - 1) }
        }
        rememberBillAnswer(question.id)
    }

    /// Yes, every few months: set its share aside each month as a bill goal,
    /// due one interval after its last charge.
    func setAsideForBill(_ question: BillQuestion) {
        guard case .every(let months) = question.kind else { return }
        let due = calendar.date(byAdding: .month, value: months, to: question.lastDate) ?? question.lastDate
        // Link the category only when no other bill is in it: a linked
        // category's spending is all paid from the goal.
        let others = recurringCharges().contains { $0.categoryId == question.categoryId }
        saveGoal(Goal(id: "bill-\(question.key)", name: Merchant.clean(question.name), kind: .bill,
                      target: question.amount, due: due, repeatsMonths: months,
                      categoryId: others ? nil : question.categoryId))
        rememberBillAnswer(question.id)
    }

    private func rememberBillAnswer(_ id: String) {
        data.billQuestionsAnswered = Array(Set(data.billQuestionsAnswered ?? []).union([id])).sorted()
    }
}
