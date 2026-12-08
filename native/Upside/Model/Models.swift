import Foundation

// MARK: - Core data types
//
// Money is stored as Int cents. Spending is negative, income positive,
// the same sign convention banks (and SimpleFIN) use.

typealias Cents = Int

/// Who an account belongs to. Spending is credited to its account's owner.
enum Owner: String, Codable, CaseIterable, Identifiable, Hashable {
    case p1, p2, shared, unassigned
    var id: String { rawValue }

    /// The owners you can pick (unassigned is just "not set yet").
    static let pickable: [Owner] = [.p1, .p2, .shared]
}

struct People: Codable, Equatable {
    var p1: String = ""
    var p2: String = ""

    var isSetUp: Bool { !p1.trimmingCharacters(in: .whitespaces).isEmpty }

    func name(_ owner: Owner) -> String {
        switch owner {
        case .p1: return p1.isEmpty ? "You" : p1
        case .p2: return p2.isEmpty ? "Partner" : p2
        case .shared: return "Shared"
        case .unassigned: return "Not set"
        }
    }

    func initial(_ owner: Owner) -> String {
        switch owner {
        case .shared: return "S"
        case .unassigned: return "?"
        default: return String(name(owner).prefix(1)).uppercased()
        }
    }
}

enum AccountKind: String, Codable, CaseIterable {
    case checking, savings, credit, loan, investment, other

    var label: String {
        switch self {
        case .checking: return "Checking"
        case .savings: return "Savings"
        case .credit: return "Credit card"
        case .loan: return "Loan"
        case .investment: return "Investment"
        case .other: return "Account"
        }
    }

    /// Loans and investments don't count toward monthly spending.
    var isOnBudgetByDefault: Bool {
        switch self {
        case .loan, .investment: return false
        default: return true
        }
    }

    /// Best guess from the bank's account name, then the balance: banks
    /// report what you owe on a card as a negative balance.
    static func guess(from name: String, balance: Cents? = nil) -> AccountKind {
        let n = name.lowercased()
        if n.contains("credit") || n.contains("card") || n.contains("visa")
            || n.contains("mastercard") || n.contains("amex") || n.contains("gold") {
            return .credit
        }
        // College plans and brokerages before "savings": "Vanguard College Savings" is a 529.
        if n.contains("529") || n.contains("college") || n.contains("vanguard") || n.contains("fidelity")
            || n.contains("schwab") {
            return .investment
        }
        if n.contains("saving") || n.contains("money market") { return .savings }
        if n.contains("mortgage") || n.contains("loan") || n.contains("auto") || n.contains("heloc")
            || n.contains("home equity") || n.contains("student") {
            return .loan
        }
        if n.contains("401") || n.contains("ira") || n.contains("brokerage")
            || n.contains("invest") || n.contains("roth") || n.contains("529") || n.contains("college")
            || n.contains("vanguard") || n.contains("fidelity") || n.contains("schwab") {
            return .investment
        }
        if n.contains("checking") { return .checking }
        // Card products whose names don't say "card".
        let cardNames = ["freedom", "sapphire", "slate", "ink ", "amazon prime", "prime visa", "rewards",
                         "cash back", "cashback", "customized cash", "unlimited", "venture", "quicksilver",
                         "savor", "double cash", "custom cash", "costco anywhere", "discover it", "platinum",
                         "blue cash", "everyday", "delta skymiles", "united explorer", "marriott bonvoy",
                         "hilton honors", "southwest rapid", "bilt", "apple", "active cash", "autograph",
                         "elite", "signature", "preferred", "world of hyatt", "aadvantage"]
        if cardNames.contains(where: { n.contains($0) }) { return .credit }
        if let balance, balance < 0 { return .credit }
        return .other
    }
}

struct Account: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var institution: String
    var kind: AccountKind
    var balance: Cents
    var owner: Owner = .unassigned
    /// Off-budget accounts (mortgage, 401k…) show in net worth only.
    var isOnBudget: Bool = true
    var lastSynced: Date?
    /// Hidden accounts keep syncing but leave Accounts, net worth and the
    /// budget. Optional so budgets saved by older versions still load.
    var hidden: Bool? = nil
    /// When the bank itself last updated this account, which can lag
    /// days behind our own sync when a connection needs attention.
    var bankUpdated: Date? = nil
    /// The bank's web address (from the bank connection), for its logo.
    var domain: String? = nil

    var isHidden: Bool { hidden == true }
    /// Counts toward spending, income and Purchases to sort.
    var countsInBudget: Bool { isOnBudget && !isHidden }
}

struct Transaction: Identifiable, Codable, Hashable {
    var id: String
    var accountId: String
    var date: Date
    var amount: Cents
    var payee: String
    var categoryId: String?
    var tripId: String?
    var isPending: Bool = false
    /// Moving money between your own accounts (card payments, transfers)
    /// isn't spending.
    var isTransfer: Bool = false
    /// The bank's own category or merchant code, when the feed sends one.
    var bankCategory: String? = nil
    /// How Upside sorted it: "sure" (known store, merchant code), "hunch"
    /// (a guess you can check), nil (you chose, or older data).
    var autoSort: String? = nil

    /// A business expense you'll be paid back for (or the reimbursement
    /// itself): kept out of the budget and income.
    var business: Bool? = nil
    /// One purchase in parts: a Costco run as groceries and home, or
    /// half each. Amounts add up to `amount`.
    var splits: [Split]? = nil
    /// Whose this is, when not the account's owner (set on split parts).
    var owner: Owner? = nil
    /// Your own note ("Mom's birthday dinner"): searchable, in the export.
    var note: String? = nil

    var isHunch: Bool { autoSort == "hunch" || autoSort == "unknown" }
    /// Upside had no clue what this was (counted as Shopping meanwhile).
    var isUnknown: Bool { autoSort == "unknown" }
    var isBusiness: Bool { business == true }
}

struct Split: Codable, Hashable {
    var categoryId: String?
    /// Negative like the purchase itself.
    var amount: Cents
    var owner: Owner? = nil
}

struct Category: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var group: String
    /// Monthly limit; nil means no limit set.
    var limit: Cents?
    var isIncome: Bool = false
    var isHidden: Bool = false
    /// Unspent money carries into next month's limit, from this month on.
    var rolloverSince: Date? = nil
    /// Where you want this limit to end up. The limit steps 10% a month
    /// toward it, from close to what you really spend.
    var goalLimit: Cents? = nil
    /// The month the limit last stepped; it steps once for each month after.
    var steppedThrough: Date? = nil

    /// The Minimize bundle: spending you want at $0 (fees, interest).
    var aimsForZero: Bool { group == Category.avoidGroup }
    static let avoidGroup = "Minimize"
}

/// A month where you cut flexible spending to save. Only that month's
/// limits change; the next month goes back to normal.
struct SavingsPlan: Codable, Equatable {
    var month: Date
    var goal: Cents
    /// Lowered limits for this month, by category id (0 = skip).
    var limits: [String: Cents]
    /// Last month's unspent money put toward cards this month.
    var cardExtra: Cents? = nil
    /// Last month's unspent money given a job this month. It comes from
    /// last month, so it's added back: this month's spending money stays put.
    var carriedIn: Cents? = nil
    /// Income above the plan that you've given a job (saved, cards or
    /// spending). Extra income waits for a decision before it's spendable.
    var extraIncomeUsed: Cents? = nil
    /// Overspending paid for this month by putting less toward savings,
    /// cards, trips or goals. The overspending itself stays on show.
    var cuts: [OverrunCut]? = nil
    /// The last of savings, cards, trips or goals you chose: more
    /// overspending this month comes from it too, until it runs out.
    var keepFrom: PlanPriority? = nil
    /// How much of that came from it on its own, after you chose.
    var autoPaid: Cents? = nil
    /// Made up this month: trips and goals money that paid for last month's
    /// overspending (savings and cards use `goal` and `cardExtra`).
    var tripsExtra: Cents? = nil
    var goalsExtra: Cents? = nil
}

struct MonthSnapshot: Codable, Equatable {
    var savings: Cents
    var cardPaydown: Cents
    var goals: Cents
    /// Set aside for trips that month (optional: older snapshots lack it).
    var trips: Cents? = nil
}

struct CategoryGroup: Identifiable {
    var name: String
    var categories: [Category]
    var id: String { name }
}

struct CardMonth: Equatable {
    var charged: Cents
    var paid: Cents
}

struct CardHealth {
    var owedNow: Cents
    /// Positive = you owe more than three months ago.
    var growthSinceThreeMonths: Cents
    var since: Date
    var thisMonth: CardMonth
    var lastMonth: CardMonth
    var paysInFull: Bool
}

struct CategorySuggestion: Identifiable, Hashable {
    var name: String
    var group: String
    var transactionIds: [String]
    var example: String
    var id: String { name }
}

/// Learned from you: "this payee always goes in this category".
struct PayeeRule: Codable, Hashable {
    var payeeKey: String
    var categoryId: String
}

struct Trip: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var start: Date
    var end: Date
    var budget: Cents?
}

/// Everything Upside stores. One value, saved as a whole.
struct BudgetData: Codable {
    var people = People()
    var accounts: [Account] = []
    var transactions: [Transaction] = []
    var categories: [Category] = Category.defaults
    var rules: [PayeeRule] = []
    var trips: [Trip] = []
    var bankConnected = false
    var lastBankSync: Date?
    var plan: SavingsPlan? {
        didSet {
            // Keep last month's plan when this month's replaces it, so last
            // month still adds up: its extra savings, covers and leftovers.
            if let old = oldValue, let new = plan,
               !Calendar.current.isDate(old.month, equalTo: new.month, toGranularity: .month) {
                previousPlan = old
            }
        }
    }
    var previousPlan: SavingsPlan?
    /// Needs attention rows you hid ("2026-11:over-dining" → the amount
    /// then). One comes back if its amount grows.
    var hiddenAttention: [String: Cents]?
    /// Each month's savings, card paydown and goals as they were while it
    /// was current ("2026-11"), so last month's wrap-up isn't redone with
    /// today's settings.
    var monthSnapshots: [String: MonthSnapshot]?
    /// People in Zelle-style payments you've told Upside about, by name
    /// ("ronald tejada" → true: one of us, so it's a transfer).
    var householdPayees: [String: Bool]?
    /// Lower paychecks you chose to plan on, by income source.
    var incomeLevels: [String: IncomeLevel]?
    /// The latest paycheck already asked about, by income source.
    var payChangeSeen: [String: String]?
    /// Alerts already sent ("2026-11:dining:80"), so each goes out once.
    /// Optional so budgets saved by older versions still load.
    var alertsSent: [String]?
    /// Money set aside each month for trips; trip purchases draw it down.
    var tripFund: TripFund?
    /// Net worth as the bank said it, by month ("2026-11"), for the chart.
    var netWorthByMonth: [String: Cents]?
    /// Paid first every month, before everyday spending.
    var priorities: Priorities?
    /// Stores you said aren't bills or subscriptions (payee keys).
    var notRecurring: [String]?
    /// Bills you stopped (cancelled, paid off, over).
    var stoppedBills: [StoppedBill]?
    /// Late bills you said are still on ("2026-11:netflix"), so each asks once a month.
    var billsKept: [String]?
    /// Bills you said are paid this month ("2026-11:veolia").
    var billsMarkedPaid: [String]?
    /// Bills categories you said are all paid this month ("2026-11:utilities").
    var billCategoriesDone: [String]?
    /// New subscriptions and price increases you said to keep (see subscriptionKey).
    var subscriptionsKept: [String]?
    /// Month-start steps done ("2026-12:income", "2026-12:plan", "2026-12:finished").
    var monthStartDone: [String]?
    /// Whose paycheck each income source is (by payer key), for paychecks
    /// into a joint account.
    var incomeOwners: [String: Owner]?
    /// Income sources you said are still paying, though they've gone quiet (payer keys).
    var incomeStillPaying: [String]?
    /// Deposits you marked "not spending" yourself (transaction ids), so a
    /// sync never turns them back into income.
    var userTransfers: [String]?
    /// Problems SimpleFIN reported on the last sync ("reconnect Bank of America").
    var syncErrors: [String]?
    /// Months whose unspent money you already decided about ("2026-10").
    var leftoverDone: [String]?
    /// Overspending being paid back out of later months' spending money.
    var paybacks: [Payback]?
    /// Money set aside for things besides trips (emergency fund, yearly bills, big purchases).
    var goals: [Goal]?
    /// Trips turned off: no trip fund, no trip set-aside in the plan.
    var tripsOff: Bool?
    /// Categories you moved between needs and wants ("dining": "need").
    var categoryKinds: [String: String]?
    /// Bill questions you answered ("monthly:<payee>", "every:<payee>").
    var billQuestionsAnswered: [String]?
    /// Transfer wording you said is saving or investing ("ROBINHOOD FUNDS"),
    /// by payee key, so future transfers like it count toward savings.
    var savingPayees: [String]?
    /// Each month's everyday limits as they stood before the first change
    /// once spending had started, by month key ("2026-11"). Month-end judges
    /// against these; mid-month changes are adjustments.
    var originalLimits: [String: [String: Cents]]?
}

/// "Pay yourself first": standing monthly amounts taken off the top.
struct Priorities: Codable, Hashable {
    var savings: Cents = 0
    var cardPaydown: Cents = 0
    /// Income you plan around; nil uses your usual. Optional so plans
    /// saved before this existed still load.
    var plannedIncome: Cents? = nil
}

/// A virtual fund: grows by `monthly` each month from `start`, shrinks
/// by everything tagged to a trip. Nothing actually moves between banks.
struct TripFund: Codable, Hashable {
    var monthly: Cents
    var start: Date
    var startingBalance: Cents = 0
    /// A savings account the trip money really sits in; its balance is the fund.
    var accountId: String? = nil
}

// MARK: - Default categories

extension Category {
    static let defaults: [Category] = [
        Category(id: "groceries", name: "Groceries & Liquor", group: "Everyday"),
        Category(id: "dining", name: "Dining & Bars", group: "Everyday"),
        Category(id: "delivery", name: "Ordering In", group: "Everyday"),
        Category(id: "gas", name: "Gas & Auto", group: "Everyday"),
        Category(id: "commute", name: "Commuting & Rides", group: "Everyday"),
        Category(id: "shopping", name: "Shopping", group: "Everyday"),
        Category(id: "entertainment", name: "Entertainment", group: "Everyday"),
        Category(id: "health", name: "Health", group: "Everyday"),
        Category(id: "personal", name: "Personal Care", group: "Everyday"),
        Category(id: "kids", name: "Kids", group: "Everyday"),
        Category(id: "pets", name: "Pets", group: "Everyday"),
        Category(id: "fitness", name: "Fitness", group: "Everyday"),
        Category(id: "home", name: "Home & Repairs", group: "Everyday"),
        Category(id: "gifts", name: "Gifts", group: "Everyday"),
        Category(id: "housing", name: "Rent / Mortgage", group: "Bills"),
        Category(id: "carpayment", name: "Car payment", group: "Bills"),
        Category(id: "utilities", name: "Utilities", group: "Bills"),
        Category(id: "phone", name: "Phone & Internet", group: "Bills"),
        Category(id: "insurance", name: "Insurance", group: "Bills"),
        Category(id: "subscriptions", name: "Subscriptions", group: "Bills"),
        Category(id: "taxes", name: "Taxes", group: "Bills"),
        Category(id: "fees", name: "Card fees & interest", group: Category.avoidGroup),
        Category(id: "bankfees", name: "Bank fees", group: Category.avoidGroup),
        Category(id: "travel", name: "Travel", group: "Trips"),
        Category(id: "income", name: "Income", group: "Income", isIncome: true),
    ]
}

extension Account {
    /// "Chase Total Checking", but "Robinhood Gold Card" rather than
    /// "Robinhood Robinhood Gold Card".
    var fullName: String {
        let brand = institution.split(separator: " ").first.map(String.init) ?? institution
        return name.localizedCaseInsensitiveContains(brand) ? name : "\(institution) \(name)"
    }
}


/// A month's overspending paid back from the months after it: all at once,
/// or spread out so one bad month doesn't leave the next with nothing.
struct Payback: Codable, Equatable, Identifiable {
    /// The month that went over ("2026-11").
    var id: String
    /// The first month paying it back.
    var start: Date
    var total: Cents
    var months: Int

    /// What month number `index` (0-based) pays: equal shares, the last one
    /// taking the rounding so they add up to the total exactly.
    func share(_ index: Int) -> Cents {
        guard index >= 0, index < months, months > 0 else { return 0 }
        let each = total / months
        return index == months - 1 ? total - each * (months - 1) : each
    }
}
