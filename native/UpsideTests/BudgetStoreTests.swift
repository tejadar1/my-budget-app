import XCTest
@testable import Upside

final class BudgetStoreTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    private func makeStore() -> BudgetStore {
        var data = BudgetData()
        data.people = People(p1: "Ron", p2: "Ana")
        data.accounts = [
            Account(id: "r", name: "Ron Checking", institution: "Chase", kind: .checking, balance: 0, owner: .p1),
            Account(id: "a", name: "Checking", institution: "BofA", kind: .checking, balance: 0, owner: .p2),
            Account(id: "m", name: "Mortgage", institution: "Chase", kind: .loan, balance: 0,
                    owner: .shared, isOnBudget: false),
        ]
        data.transactions = [
            // Three previous months of groceries: $300, $600, $900 → usual $600.
            Transaction(id: "1", accountId: "r", date: date(2026, 7, 5), amount: -30_000, payee: "Kroger", categoryId: "groceries"),
            Transaction(id: "2", accountId: "a", date: date(2026, 8, 5), amount: -60_000, payee: "Kroger", categoryId: "groceries"),
            Transaction(id: "3", accountId: "r", date: date(2026, 9, 5), amount: -90_000, payee: "Kroger", categoryId: "groceries"),
            // This month (October): Ron $100, Ana $50, a $20 refund.
            Transaction(id: "4", accountId: "r", date: date(2026, 10, 2), amount: -10_000, payee: "Kroger", categoryId: "groceries"),
            Transaction(id: "5", accountId: "a", date: date(2026, 10, 3), amount: -5_000, payee: "Trader Joe's", categoryId: "groceries"),
            Transaction(id: "6", accountId: "a", date: date(2026, 10, 4), amount: 2_000, payee: "Trader Joe's", categoryId: "groceries"),
            // Off-budget, transfers and income don't count as spending.
            Transaction(id: "7", accountId: "m", date: date(2026, 10, 1), amount: -200_000, payee: "Mortgage", categoryId: "housing"),
            Transaction(id: "8", accountId: "r", date: date(2026, 10, 1), amount: -50_000, payee: "Transfer", categoryId: "groceries", isTransfer: true),
            Transaction(id: "9", accountId: "r", date: date(2026, 10, 1), amount: 300_000, payee: "Payroll", categoryId: "income"),
            // Needs sorting.
            Transaction(id: "10", accountId: "a", date: date(2026, 10, 5), amount: -1_200, payee: "SQ *BLUE BOTTLE #12", categoryId: nil),
            Transaction(id: "11", accountId: "r", date: date(2026, 10, 6), amount: -900, payee: "SQ *BLUE BOTTLE #7", categoryId: nil),
        ]
        let store = BudgetStore(data: data, isDemo: true)
        store.calendar = calendar
        store.now = { self.date(2026, 10, 15) }
        return store
    }

    func testSpentThisMonthNetsRefundsAndIgnoresTransfersAndOffBudget() {
        let store = makeStore()
        XCTAssertEqual(store.spent("groceries", in: store.currentMonth), 13_000)
        XCTAssertEqual(store.spent("housing", in: store.currentMonth), 0)
    }

    func testUsualIsThreeMonthAverage() {
        let store = makeStore()
        // Ron's account: Jul $300, Aug $0, Sep $900 → $400. Ana's starts in
        // August: Aug $600, Sep $0 → $300. Usual $700.
        XCTAssertEqual(store.averageSpent("groceries", before: store.currentMonth), 70_000)
    }

    func testWhoSpent() {
        let store = makeStore()
        let byOwner = store.spentByOwner(categoryId: "groceries", in: store.currentMonth)
        XCTAssertEqual(byOwner[.p1], 10_000)
        XCTAssertEqual(byOwner[.p2], 3_000)
    }

    func testLimitsFromAveragesRoundUpToTenDollars() {
        let store = makeStore()
        store.setLimitsFromAverages()
        XCTAssertEqual(store.category("groceries")?.limit, 70_000)
        XCTAssertTrue(store.hasLimits)
    }

    func testTopCategoriesSkipUnusedOnes() {
        let store = makeStore()
        XCTAssertEqual(store.topCategories(in: store.currentMonth).map(\.id), ["groceries"])
    }

    func testCategorizingRemembersTheStore() {
        let store = makeStore()
        XCTAssertEqual(store.uncategorized.count, 2)
        store.categorize("10", as: "dining")
        XCTAssertEqual(store.uncategorized.count, 0, "the other Blue Bottle purchase is sorted too")
        XCTAssertEqual(BankSync.categorize(payee: "SQ *BLUE BOTTLE #99", amount: -500, rules: store.data.rules), "dining")
    }


    func testSortingOneOffersTheOthersWithTheSameName() {
        let store = makeStore()
        // Another Blue Bottle purchase already sitting in Shopping.
        store.data.transactions.append(Transaction(id: "12", accountId: "a", date: date(2026, 9, 9), amount: -800,
                                                   payee: "SQ *BLUE BOTTLE #3", categoryId: "shopping"))
        let prompt = store.sort("10", as: "dining")
        XCTAssertEqual(Set(prompt?.otherIds ?? []), ["11", "12"])
        XCTAssertEqual(store.uncategorized.count, 1, "the others wait for your answer")

        store.sortAll(prompt!)
        XCTAssertEqual(store.data.transactions.first { $0.id == "12" }?.categoryId, "dining")
        XCTAssertTrue(store.uncategorized.isEmpty)
        XCTAssertEqual(BankSync.categorize(payee: "SQ *BLUE BOTTLE #99", amount: -500, rules: store.data.rules), "dining")
        XCTAssertNil(store.sort("12", as: "dining"), "nothing left to offer")
    }
    func testPayeeKeyIgnoresStoreNumbers() {
        XCTAssertEqual(BudgetStore.payeeKey("KROGER #123 CINCINNATI OH"), "kroger cincinnati")
        XCTAssertEqual(BudgetStore.payeeKey("Kroger 456"), "kroger")
    }

    func testOwnerGuessing() {
        let people = People(p1: "Ron", p2: "Ana Tejada")
        XCTAssertEqual(BudgetStore.guessOwner("Joint Checking", people: people), .shared)
        XCTAssertEqual(BudgetStore.guessOwner("RON'S CHECKING", people: people), .p1)
        XCTAssertEqual(BudgetStore.guessOwner("Ana Savings", people: people), .p2)
        XCTAssertEqual(BudgetStore.guessOwner("Total Checking", people: people), .unassigned)
    }

    func testBuiltInCategories() {
        XCTAssertEqual(BankSync.categorize(payee: "STARBUCKS STORE 1234", amount: -650, rules: []), "dining")
        XCTAssertEqual(BankSync.categorize(payee: "PAYROLL DEPOSIT ACME", amount: 250_000, rules: []), "income")
        XCTAssertTrue(BankSync.looksLikeTransfer("CHASE CREDIT CARD PAYMENT THANK YOU"))
    }

    func testDemoDataLooksRealistic() {
        let data = DemoData.make()
        let store = BudgetStore(data: data, isDemo: true)
        XCTAssertGreaterThan(store.totalSpent(in: store.currentMonth), 0)
        XCTAssertFalse(store.topCategories(in: store.currentMonth).isEmpty)
        XCTAssertEqual(store.toCheck.count, 3)
    }


    func testAccountFullNameSkipsRepeatedBank() {
        let card = Account(id: "c", name: "Robinhood Gold Card", institution: "Robinhood", kind: .credit, balance: 0, owner: .p1)
        let checking = Account(id: "k", name: "Total Checking", institution: "Chase", kind: .checking, balance: 0, owner: .p1)
        XCTAssertEqual(card.fullName, "Robinhood Gold Card")
        XCTAssertEqual(checking.fullName, "Chase Total Checking")
    }

    func testSixMonthsOfHistoryIsFetchedInPiecesUnder90Days() {
        let end = date(2026, 11, 1)
        let start = end.addingTimeInterval(-Double(BankSync.historyDays) * 86_400)
        let pieces = BankSync.windows(from: start, to: end)
        XCTAssertEqual(pieces.count, 4)
        XCTAssertEqual(pieces.first?.end, end)
        XCTAssertEqual(pieces.last?.start, start)
        XCTAssertTrue(pieces.allSatisfy { $0.duration <= 90 * 86_400 })
        for (a, b) in zip(pieces, pieces.dropFirst()) { XCTAssertEqual(a.start, b.end) } // no gaps
    }

    // MARK: Bills, trends, search

    func testFindsBillsPriceIncreasesAndNewSubscriptions() {
        let store = makeStore()
        func add(_ payee: String, _ category: String, _ m: Int, _ d: Int, _ cents: Cents) {
            store.data.transactions.append(Transaction(id: "\(payee)\(m)", accountId: "r", date: date(2026, m, d),
                                                       amount: -cents, payee: payee, categoryId: category))
        }
        for m in 7...9 { add("Netflix", "subscriptions", m, 8, 1_549) }
        add("Netflix", "subscriptions", 10, 8, 1_799)
        for m in 7...9 { add("Verizon Wireless", "phone", m, 18, 14_000) }
        for m in 8...9 { add("Peacock", "subscriptions", m, 22, 799) }
        add("Lenny's Bagels", "dining", 7, 6, 1_450); add("Lenny's Bagels", "dining", 8, 9, 1_380)
        add("Lenny's Bagels", "dining", 9, 7, 1_520); add("Lenny's Bagels", "dining", 10, 5, 1_410)
        for m in 7...10 { add("Planet Fitness", "personal", m, 3, 2_499) }

        let bills = Dictionary(uniqueKeysWithValues: store.recurringCharges().map { ($0.name, $0) })
        XCTAssertNil(bills["Kroger"], "groceries vary too much to be a bill")
        XCTAssertNil(bills["Lenny's Bagels"], "a monthly breakfast spot isn't a bill")
        XCTAssertNotNil(bills["Planet Fitness"], "same price every month is")

        XCTAssertEqual(bills["Netflix"]?.paidThisMonth, true)
        XCTAssertEqual(bills["Netflix"]?.priceIncrease, 250)
        XCTAssertEqual(bills["Netflix"]?.isNew, false)

        XCTAssertEqual(bills["Verizon Wireless"]?.paidThisMonth, false)
        XCTAssertEqual(bills["Verizon Wireless"]?.dueDate.map { calendar.component(.day, from: $0) }, 18)
        XCTAssertNil(bills["Verizon Wireless"]?.priceIncrease)

        XCTAssertEqual(bills["Peacock"]?.isNew, true)
        XCTAssertEqual(bills["Peacock"]?.isSubscription, true)
    }

    func testMonthlySpentStopsAtTheStartOfHistory() {
        let store = makeStore()
        let points = store.monthlySpent("groceries", endingAt: store.currentMonth)
        XCTAssertEqual(points.map(\.spent), [30_000, 60_000, 90_000, 13_000])
    }

    func testTrendNoteTellsATrendFromAOneOff() {
        func points(_ values: [Cents]) -> [MonthSpend] {
            values.enumerated().map { MonthSpend(month: date(2026, $0.offset + 1, 1), spent: $0.element) }
        }
        XCTAssertEqual(BudgetStore.trendNote(points([10_000, 20_000, 30_000])), "Up three months in a row.")
        XCTAssertEqual(BudgetStore.trendNote(points([30_000, 20_000, 10_000])), "Down three months in a row.")
        XCTAssertTrue(BudgetStore.trendNote(points([10_000, 10_000, 50_000, 10_000, 11_000]))?
            .hasPrefix("March was unusually high") ?? false)
        XCTAssertNil(BudgetStore.trendNote(points([10_000, 10_500, 10_000, 10_200])))
    }

    func testSearchByStoreOrAmount() {
        let store = makeStore()
        XCTAssertEqual(Set(store.search("kroger").map(\.id)), ["1", "2", "3", "4"])
        XCTAssertEqual(store.search("$50.00").map(\.id), ["5"])
        XCTAssertEqual(BudgetStore.parseAmount("1,200"), 120_000)
        XCTAssertEqual(BudgetStore.parseAmount("84.12"), 8_412)
        XCTAssertNil(BudgetStore.parseAmount("84.123"))
        XCTAssertTrue(store.search("  ").isEmpty)
    }

    func testRecommendedCategoriesFromWhatYouBuy() {
        let store = makeStore()
        store.data.transactions += [
            Transaction(id: "t1", accountId: "r", date: date(2026, 9, 3), amount: -290, payee: "MTA*NYCT PAYGO", categoryId: nil),
            Transaction(id: "t2", accountId: "r", date: date(2026, 10, 3), amount: -290, payee: "MTA*NYCT PAYGO", categoryId: nil),
            Transaction(id: "f1", accountId: "a", date: date(2026, 10, 1), amount: -4_000, payee: "PLANET FITNESS", categoryId: "personal"),
            Transaction(id: "c1", accountId: "a", date: date(2026, 10, 2), amount: -5_000, payee: "TESLA SUPERCHARGER", categoryId: "gas"),
            Transaction(id: "g1", accountId: "r", date: date(2026, 10, 4), amount: -9_500, payee: "BETHPAGE STATE PARK GOLF", categoryId: nil),
            Transaction(id: "g2", accountId: "r", date: date(2026, 9, 12), amount: -18_900, payee: "PGA TOUR SUPERSTORE", categoryId: "shopping"),
            Transaction(id: "g3", accountId: "r", date: date(2026, 9, 20), amount: -6_400, payee: "GOLFNOW*TEE TIME", categoryId: nil),
        ]
        let recommended = store.recommendedCategories()
        // MTA now has a home (Commuting & Rides), so no Transit suggestion.
        XCTAssertEqual(Set(recommended.map(\.name)), ["Golf"]) // two Blue Bottles aren't enough for Coffee; Fitness is standard now
        let golfSuggestion = recommended.first { $0.name == "Golf" }!
        XCTAssertEqual(golfSuggestion.transactionIds.count, 3)
        XCTAssertEqual(store.monthlyAverage(of: golfSuggestion), 17_400)

        store.accept(golfSuggestion)
        let golf = store.data.categories.first { $0.name == "Golf" }
        XCTAssertNotNil(golf)
        XCTAssertEqual(store.data.transactions.first { $0.id == "g2" }?.categoryId, golf?.id)
        XCTAssertFalse(store.recommendedCategories().contains { $0.name == "Golf" })
        XCTAssertEqual(BankSync.categorize(payee: "TESLA SUPERCHARGER US", amount: -1_000, rules: []), "gas")
        let expected: [(String, String)] = [
            ("VEOLIA WATER NEW YORK", "utilities"), ("AMAZON PRIME*2K4", "subscriptions"), ("AMZN Mktp US", "shopping"),
            ("UBER *EATS", "delivery"), ("UBER *TRIP", "commute"), ("UBER EATS PENDING", "delivery"),
            ("COMEDY CELLAR", "entertainment"), ("STOP & SHOP 0412", "groceries"), ("SHAKE SHACK 1102", "dining"),
            ("METLIFE AUTO", "insurance"), ("DUANE READE #14", "health"), ("GREAT CLIPS", "personal"),
            ("PETSMART 1234", "pets"), ("HERTZ RENT-A-CAR", "travel"), ("T-MOBILE AUTOPAY", "phone"),
            ("MR. COOPER MORTGAGE", "housing"), ("BOOKING.COM HOTEL", "travel"), ("TICKETMASTER", "entertainment"),
        ]
        for (payee, category) in expected {
            XCTAssertEqual(BankSync.categorize(payee: payee, amount: -2_000, rules: []), category, payee)
        }
        XCTAssertNotEqual(BankSync.categorize(payee: "ACME CONSULTANTS", amount: -2_000, rules: []), "personal")
        XCTAssertEqual(store.transferLabel(Transaction(id: "x", accountId: "r", date: date(2026, 10, 1), amount: -5_000,
                                                       payee: "CHASE CREDIT CRD AUTOPAY", isTransfer: true)), "Credit card payment")
        XCTAssertEqual(store.transferLabel(Transaction(id: "y", accountId: "r", date: date(2026, 10, 1), amount: -5_000,
                                                       payee: "ONLINE TRANSFER TO SAV 1234", isTransfer: true)), "Transfer")
        for bill in ["CON ED OF NY", "CONSOLIDATED EDISON CO", "CONEDISON BILL PAYMENT", "NATIONAL GRID NY", "PSEG LI"] {
            XCTAssertEqual(BankSync.categorize(payee: bill, amount: -9_000, rules: []), "utilities", bill)
        }
    }

    func testResortForgetsChoicesButKeepsTrips() {
        let store = makeStore()
        store.saveTrip(Trip(id: "t", name: "Miami", start: date(2026, 10, 2), end: date(2026, 10, 4)))
        store.setTrip("4", "t")
        store.categorize("10", as: "shopping") // Blue Bottle, wrongly
        XCTAssertFalse(store.data.rules.isEmpty)

        store.resortAllPurchases()
        XCTAssertTrue(store.data.rules.isEmpty)
        XCTAssertEqual(store.data.transactions.first { $0.id == "10" }?.categoryId, "dining")
        XCTAssertEqual(store.data.transactions.first { $0.id == "4" }?.categoryId, "groceries")
        XCTAssertEqual(store.data.transactions.first { $0.id == "4" }?.tripId, "t")
        XCTAssertEqual(store.data.transactions.first { $0.id == "8" }?.isTransfer, true)
        XCTAssertEqual(store.data.transactions.first { $0.id == "9" }?.categoryId, "income")
    }

    func testEveryCardIsRecognized() {
        for name in ["Freedom Unlimited", "Sapphire Preferred", "Customized Cash Rewards", "Venture X",
                     "Robinhood Gold Card", "Amazon Prime Visa", "Discover it Cash Back"] {
            XCTAssertEqual(AccountKind.guess(from: name), .credit, name)
        }
        XCTAssertEqual(AccountKind.guess(from: "Account 1234", balance: -45_000), .credit)
        XCTAssertEqual(AccountKind.guess(from: "Online Savings"), .savings)
        XCTAssertEqual(AccountKind.guess(from: "Total Checking"), .checking)
        XCTAssertEqual(AccountKind.guess(from: "Home Mortgage", balance: -30_000_000), .loan)
        XCTAssertEqual(AccountKind.guess(from: "Account 5678", balance: 12_000), .other)
    }

    func testPartialFirstMonthIsLeftOutOfAveragesAndCharts() {
        let store = makeStore()
        // History now starts June 20: June is partial.
        store.data.transactions.append(Transaction(id: "jun", accountId: "r", date: date(2026, 6, 20), amount: -1_000,
                                                   payee: "Kroger", categoryId: "groceries"))
        XCTAssertEqual(store.firstFullMonth, store.monthStart(date(2026, 7, 1)))
        XCTAssertEqual(store.monthlySpent("groceries", endingAt: store.currentMonth).count, 4)
    }

    func testUsualIncome() {
        let store = makeStore()
        for m in 7...9 {
            store.data.transactions.append(Transaction(id: "pay\(m)", accountId: "r", date: date(2026, m, 15),
                                                       amount: 280_000 + m * 1_000, payee: "Payroll", categoryId: "income"))
        }
        XCTAssertEqual(store.averageIncome(before: store.currentMonth), 288_000)
    }

    func testBarsFoldIntoDining() {
        var data = BudgetData()
        data.categories.append(Category(id: "bars-1a2b", name: "Bars", group: "Everyday", limit: 10_000))
        if let d = data.categories.firstIndex(where: { $0.id == "dining" }) { data.categories[d].limit = 30_000 }
        data.rules = [PayeeRule(payeeKey: "dead rabbit", categoryId: "bars-1a2b")]
        data.transactions = [Transaction(id: "b", accountId: "x", date: date(2026, 10, 3), amount: -4_200,
                                         payee: "DEAD RABBIT", categoryId: "bars-1a2b")]
        BudgetStore.mergeBarsIntoDining(&data)
        XCTAssertNil(data.categories.first { $0.name == "Bars" })
        XCTAssertEqual(data.transactions[0].categoryId, "dining")
        XCTAssertEqual(data.rules[0].categoryId, "dining")
        XCTAssertEqual(data.categories.first { $0.id == "dining" }?.limit, 40_000)
        XCTAssertEqual(data.categories.first { $0.id == "dining" }?.name, "Dining & Bars")
        XCTAssertEqual(BankSync.categorize(payee: "THE PEOPLES WINE BAR", amount: -6_000, rules: []), "dining")
        XCTAssertEqual(BankSync.categorize(payee: "OTHER HALF BREWING", amount: -3_000, rules: []), "dining")
        XCTAssertEqual(BankSync.categorize(payee: "DEAD RABBIT BAR", amount: -3_000, rules: []), "dining")
        XCTAssertEqual(BankSync.categorize(payee: "BARNES & NOBLE #2675", amount: -3_000, rules: []), "shopping")
    }

    func testBankCategoryOrMerchantCodeSortsUnknownStores() throws {
        XCTAssertEqual(BankSync.categorize(payee: "ZZ UNKNOWN 44", amount: -2_000, rules: [], bankCategory: "mcc:5813"), "dining")
        XCTAssertEqual(BankSync.categorize(payee: "ZZ UNKNOWN 44", amount: -2_000, rules: [], bankCategory: "Bars & Nightlife"), "dining")
        XCTAssertEqual(BankSync.categorize(payee: "ZZ UNKNOWN 44", amount: -2_000, rules: [], bankCategory: "mcc:5411"), "groceries")
        XCTAssertNil(BankSync.categorize(payee: "ZZ UNKNOWN 44", amount: -2_000, rules: [], bankCategory: nil))
        // Store lists and your rules come first.
        XCTAssertEqual(BankSync.categorize(payee: "KROGER", amount: -2_000, rules: [], bankCategory: "mcc:5813"), "groceries")

        let json = #"{"id":"t1","posted":1790000000,"amount":"-12.00","description":"X","extra":{"category":"Restaurants","mcc":5812,"nested":{"a":1}}}"#
        let t = try JSONDecoder().decode(SimpleFIN.SFTransaction.self, from: Data(json.utf8))
        XCTAssertEqual(t.extra?.bankCategory, "mcc:5812")
        let plain = try JSONDecoder().decode(SimpleFIN.SFTransaction.self,
                                             from: Data(#"{"id":"t2","posted":1,"amount":"-1","description":"Y"}"#.utf8))
        XCTAssertNil(plain.extra)
    }

    func testHiddenAccountLeavesTheBudget() {
        let store = makeStore()
        store.data.accounts[1].balance = 50_000 // Ana's checking
        let netBefore = store.netWorth
        store.setHidden("a", true)
        XCTAssertEqual(store.spent("groceries", in: store.currentMonth), 10_000, "Ana's groceries no longer count")
        XCTAssertFalse(store.uncategorized.contains { $0.accountId == "a" })
        XCTAssertEqual(store.netWorth, netBefore - 50_000)
        XCTAssertEqual(store.hiddenAccounts.map(\.id), ["a"])
        store.setHidden("a", false)
        XCTAssertEqual(store.spent("groceries", in: store.currentMonth), 13_000)
        XCTAssertNil(store.data.accounts[1].hidden)
    }

    func testMaximizeSavedAndCardPayoffMinimizeFees() {
        let store = makeStore()
        store.data.accounts.append(Account(id: "s", name: "Online Savings", institution: "Ally", kind: .savings, balance: 0))
        store.data.accounts.append(Account(id: "c", name: "Gold", institution: "Robinhood", kind: .credit, balance: 0))
        store.data.transactions += [
            Transaction(id: "s1", accountId: "s", date: date(2026, 10, 2), amount: 50_000, payee: "From CHK", isTransfer: true),
            Transaction(id: "s2", accountId: "s", date: date(2026, 10, 9), amount: -10_000, payee: "To CHK", isTransfer: true),
            Transaction(id: "s3", accountId: "s", date: date(2026, 10, 31), amount: 120, payee: "Interest Paid"),
            Transaction(id: "c1", accountId: "c", date: date(2026, 10, 3), amount: -20_000, payee: "Target", categoryId: "shopping"),
            Transaction(id: "c2", accountId: "c", date: date(2026, 10, 20), amount: 35_000, payee: "Payment Thank You", isTransfer: true),
            Transaction(id: "f1", accountId: "r", date: date(2026, 10, 5), amount: -300, payee: "NON-CHASE ATM FEE", categoryId: "bankfees"),
            Transaction(id: "f2", accountId: "c", date: date(2026, 10, 25), amount: -1_500, payee: "INTEREST CHARGE", categoryId: "fees"),
        ]
        let month = store.currentMonth
        XCTAssertEqual(store.savedAndInvested(in: month), 40_000, "in minus out, interest doesn't count")
        XCTAssertEqual(store.extraCardPayoff(in: month), 13_500, "paid $350 vs $215 charged (incl. interest)")
        XCTAssertEqual(store.minimizeSpent(in: month), 1_800)
        XCTAssertEqual(BankSync.categorize(payee: "NON-CHASE ATM FEE", amount: -300, rules: []), "bankfees")
        XCTAssertEqual(BankSync.categorize(payee: "MONTHLY MAINTENANCE FEE", amount: -1_200, rules: []), "bankfees")
        XCTAssertEqual(BankSync.categorize(payee: "PURCHASE INTEREST CHARGE", amount: -900, rules: []), "fees")
        for plan in ["MY CHASE PLAN FEE", "PLAN IT FEE", "MONTHLY PLAN FEE", "CITI FLEX PAY FEE"] {
            XCTAssertEqual(BankSync.categorize(payee: plan, amount: -1_299, rules: []), "fees", plan)
        }
        XCTAssertTrue(store.category("bankfees")?.aimsForZero ?? false)
    }

    func testTaxes() {
        for payee in ["IRS USATAXPYMT 2026", "NYS DTF PIT TAX PAYMENT", "INTUIT *TURBOTAX", "NYC DOF PROPERTY TAX"] {
            XCTAssertEqual(BankSync.categorize(payee: payee, amount: -50_000, rules: []), "taxes", payee)
        }
        XCTAssertFalse(BankSync.looksLikeTransfer("IRS USATAXPYMT 2026"))
        XCTAssertEqual(BankSync.categorize(payee: "IRS TREAS 310 TAX REF", amount: 120_000, rules: []), "income")
        XCTAssertEqual(makeStore().category("taxes")?.group, "Bills")
    }

    func testCollegeSavingsCountsAsSavedNotSpent() {
        let store = makeStore()
        let t = Transaction(id: "v", accountId: "r", date: date(2026, 10, 6), amount: -25_000,
                            payee: "VANGUARD COLLEGE 529 PLAN", isTransfer: BankSync.looksLikeTransfer("VANGUARD COLLEGE 529 PLAN"))
        XCTAssertTrue(t.isTransfer)
        store.data.transactions.append(t)
        XCTAssertEqual(store.savedAndInvested(in: store.currentMonth), 25_000)
        XCTAssertEqual(store.transferLabel(t), "Saved & invested")
        XCTAssertEqual(AccountKind.guess(from: "Vanguard College Savings"), .investment)

        // Once the 529 account is connected, its deposit counts instead (not twice).
        store.data.accounts.append(Account(id: "529", name: "NY 529 College Savings", institution: "Vanguard",
                                           kind: .investment, balance: 0))
        store.data.transactions.append(Transaction(id: "v2", accountId: "529", date: date(2026, 10, 7), amount: 25_000,
                                                   payee: "Contribution", isTransfer: true))
        XCTAssertEqual(store.savedAndInvested(in: store.currentMonth), 25_000)
    }

    func testCommutingAndCarPayments() {
        for (payee, category) in [("MTA*NYCT PAYGO", "commute"), ("LIRR ETIX", "commute"), ("CITI BIKE", "commute"),
                                  ("LYFT *RIDE SUN", "commute"), ("CURB NYC TAXI", "commute"), ("NYC SUBWAY FARE", "commute"), ("SUBWAY 41022", "dining"),
                                  ("TESLA SUPERCHARGER", "gas"), ("E-ZPASS NY", "gas"),
                                  ("TESLA FINANCE PAYMENT", "carpayment"), ("ALLY AUTO PMT", "carpayment"),
                                  ("CHASE AUTO LOAN PMT", "carpayment")] {
            XCTAssertEqual(BankSync.categorize(payee: payee, amount: -3_000, rules: []), category, payee)
        }
        XCTAssertFalse(BankSync.looksLikeTransfer("CHASE AUTO PMT"), "a car payment isn't a card payment")

        // Old data: Uber and MTA were in Gas & Auto; a Transit category existed.
        var data = BudgetData()
        data.categories.append(Category(id: "transit-9", name: "Transit", group: "Everyday"))
        data.rules = [PayeeRule(payeeKey: "uber trip", categoryId: "gas")]
        data.transactions = [
            Transaction(id: "1", accountId: "x", date: date(2026, 10, 1), amount: -2_000, payee: "UBER *TRIP", categoryId: "gas"),
            Transaction(id: "2", accountId: "x", date: date(2026, 10, 1), amount: -290, payee: "OMNY", categoryId: "transit-9"),
            Transaction(id: "3", accountId: "x", date: date(2026, 10, 1), amount: -4_000, payee: "SHELL OIL", categoryId: "gas"),
            Transaction(id: "4", accountId: "x", date: date(2026, 10, 1), amount: -60_000, payee: "TESLA FINANCE", categoryId: "gas"),
        ]
        BudgetStore.splitCommuteFromGas(&data)
        XCTAssertEqual(data.transactions.map { $0.categoryId }, ["commute", "commute", "gas", "carpayment"])
        XCTAssertEqual(data.rules.first?.categoryId, "commute")
        XCTAssertNil(data.categories.first { $0.name == "Transit" })
    }

    func testLoanPaymentsDontPairAsTransfers() {
        var data = BudgetData()
        data.accounts = [
            Account(id: "chk", name: "Checking", institution: "Chase", kind: .checking, balance: 0),
            Account(id: "car", name: "Auto Loan", institution: "Tesla", kind: .loan, balance: 0, isOnBudget: false),
        ]
        let day = date(2026, 10, 1)
        data.transactions = [
            Transaction(id: "out", accountId: "chk", date: day, amount: -60_000, payee: "ACH DEBIT 1234", categoryId: nil),
            Transaction(id: "in", accountId: "car", date: day, amount: 60_000, payee: "Payment", categoryId: nil),
        ]
        BankSync.markTransfers(&data)
        XCTAssertEqual(data.transactions.first { $0.id == "out" }?.isTransfer, false)
    }

    func testHunchesReadTheStoreNameAndRetryOldShoppingGuesses() {
        let store = makeStore()
        func add(_ id: String, _ payee: String, _ category: String? = nil, _ sort: String? = nil) {
            store.data.transactions.append(Transaction(id: id, accountId: "r", date: date(2026, 10, 5), amount: -1_000,
                                                       payee: payee, categoryId: category, autoSort: sort))
        }
        add("dogs", "FRANKIES DOGS ON THE GO")
        add("etix", "ETIX TICKET", "shopping", "hunch")  // an old fallback guess
        add("fan", "TEAMFANSHOP")
        add("zeffy", "ZEFFY* DONATION")
        add("press", "PRESS")
        add("mine", "PRESS COFFEE", "shopping")           // you sorted this one: left alone
        BudgetStore.fillHunches(&store.data)
        let category = { (id: String) in store.data.transactions.first { $0.id == id }?.categoryId }
        XCTAssertEqual(category("dogs"), "dining")
        XCTAssertEqual(category("etix"), "entertainment", "old Shopping hunches get another look")
        XCTAssertEqual(category("fan"), "shopping")
        XCTAssertEqual(category("zeffy"), "gifts")
        XCTAssertEqual(category("mine"), "shopping")
        // "Press" alone: the store you sorted starts with the same word.
        XCTAssertEqual(category("press"), "shopping")
        XCTAssertEqual(store.data.transactions.first { $0.id == "press" }?.isUnknown, false)
    }

    func testEverythingGetsSortedAndHunchesWaitForAQuickCheck() {
        let store = makeStore()
        store.data.transactions += [
            Transaction(id: "l1", accountId: "r", date: date(2026, 9, 2), amount: -900, payee: "LUNA BAKERY BROOKLYN", categoryId: "dining"),
            Transaction(id: "l2", accountId: "r", date: date(2026, 10, 2), amount: -1_100, payee: "LUNA BAKERY BROOKLYN", categoryId: nil),
            Transaction(id: "z", accountId: "a", date: date(2026, 10, 3), amount: -4_000, payee: "ZZQX HOLDINGS LLC", categoryId: nil),
        ]
        BudgetStore.fillHunches(&store.data)
        XCTAssertTrue(store.data.transactions.filter { $0.amount < 0 && !$0.isTransfer }.allSatisfy { $0.categoryId != nil },
                      "every purchase has a category")
        XCTAssertEqual(store.data.transactions.first { $0.id == "l2" }?.categoryId, "dining", "same store, sorted like before")
        XCTAssertEqual(store.data.transactions.first { $0.id == "z" }?.categoryId, "shopping", "nothing to go on")
        XCTAssertEqual(store.data.transactions.first { $0.id == "z" }?.isUnknown, true, "so Check these asks")
        XCTAssertTrue(Set(store.toCheck.map(\.id)).isSuperset(of: ["l2", "z"]))

        store.confirm("l2")
        XCTAssertFalse(store.toCheck.contains { $0.id == "l2" })
        XCTAssertEqual(BankSync.categorize(payee: "LUNA BAKERY BROOKLYN", amount: -500, rules: store.data.rules), "dining")

        // A known store is sure, the bank's text category is a hunch, a merchant code is sure.
        XCTAssertEqual(BankSync.sortSource(payee: "KROGER", amount: -1, rules: []).autoSort, "sure")
        XCTAssertEqual(BankSync.sortSource(payee: "ZZ", amount: -1, rules: [], bankCategory: "Restaurants").autoSort, "hunch")
        XCTAssertEqual(BankSync.sortSource(payee: "ZZ", amount: -1, rules: [], bankCategory: "mcc:5812").autoSort, "sure")
    }

    func testRecalculatingLimitsResetsFromTheLastThreeMonths() {
        let store = makeStore()
        store.setLimit("groceries", 99_900)
        store.setLimit("gifts", 5_000) // nothing spent on gifts lately
        store.setLimitsFromAverages()
        XCTAssertEqual(store.category("groceries")?.limit, 70_000, "usual $700")
        XCTAssertNil(store.category("gifts")?.limit)
        XCTAssertEqual(store.averagingMonths(before: store.currentMonth).count, 3)
    }

    func testABankWithShortHistoryIsntCountedAsZero() {
        let store = makeStore()
        // A card connected with only 30 days of history: $450 of dining in October so far,
        // $300 in September (from the 20th on, so September is partial for this card).
        store.data.accounts.append(Account(id: "new", name: "New Card", institution: "Amex", kind: .credit, balance: 0))
        store.data.transactions += [
            Transaction(id: "n1", accountId: "new", date: date(2026, 9, 20), amount: -30_000, payee: "Chipotle", categoryId: "dining"),
            Transaction(id: "n2", accountId: "new", date: date(2026, 10, 3), amount: -45_000, payee: "Chipotle", categoryId: "dining"),
        ]
        // Old way: $300 over 3 months = $100. The card has no full month yet, so it adds nothing
        // rather than dragging the usual down.
        XCTAssertEqual(store.averageSpent("dining", before: store.currentMonth), 0)

        // A month later (November), its October counts on its own: $450.
        store.now = { self.date(2026, 11, 15) }
        XCTAssertEqual(store.averageSpent("dining", before: store.currentMonth), 45_000)
    }

    func testPaidOnTheFirstButDepositedEarlyCountsForTheRightMonth() {
        let store = makeStore()
        // Usually paid on the 1st; August 1, 2026 is a Saturday, so it arrived July 31.
        for (id, m, d) in [("p1", 7, 1), ("p2", 7, 31), ("p3", 9, 1), ("p4", 10, 1)] {
            store.data.transactions.append(Transaction(id: id, accountId: "r", date: date(2026, m, d), amount: 100_000,
                                                       payee: "ACME CORP PAYROLL", categoryId: "income"))
        }
        XCTAssertEqual(store.income(in: store.monthStart(date(2026, 7, 1))), 100_000, "not two paychecks in July")
        XCTAssertEqual(store.income(in: store.monthStart(date(2026, 8, 1))), 100_000, "August's arrived July 31")
    }

    func testBiweeklyPayHasExtraPaychecksAndASteadyUsual() {
        let store = makeStore()
        store.data.transactions.removeAll { $0.categoryId == "income" }
        var day = date(2026, 7, 3)
        var n = 0
        while day < date(2026, 10, 15) {
            n += 1
            store.data.transactions.append(Transaction(id: "b\(n)", accountId: "r", date: day, amount: 200_000,
                                                       payee: "BIWEEKLY INC PAYROLL", categoryId: "income"))
            day = day.addingTimeInterval(14 * 86_400)
        }
        let july = store.monthStart(date(2026, 7, 1))
        XCTAssertEqual(store.paychecks(in: july).count, 3) // Jul 3, 17, 31
        XCTAssertEqual(store.paychecks(in: july).extra, 1)
        XCTAssertEqual(store.averageIncome(before: store.currentMonth), 400_000, "two $2,000 paychecks; the third is a bonus")
    }

    func testTwiceAMonthPayIsNotMistakenForBiweekly() {
        let store = makeStore()
        store.data.transactions.removeAll { $0.categoryId == "income" }
        for m in 7...10 {
            for d in [1, 15] {
                store.data.transactions.append(Transaction(id: "s\(m)-\(d)", accountId: "r", date: date(2026, m, d),
                                                           amount: 150_000, payee: "PAYROLL DEPOSIT", categoryId: "income"))
            }
        }
        XCTAssertEqual(store.paychecks(in: store.currentMonth).extra, 0)
        XCTAssertEqual(store.averageIncome(before: store.currentMonth), 300_000)
    }

    func testTuitionIsABillTheSavingsPlanLeavesAlone() {
        let store = makeStore()
        store.data.transactions.append(Transaction(id: "t", accountId: "r", date: date(2026, 9, 5), amount: -150_000,
                                                   payee: "FACTSMGT TUITION", categoryId: nil))
        let education = store.recommendedCategories().first { $0.name == "Education" }
        XCTAssertEqual(education?.group, "Bills")
        store.accept(education!)
        let category = store.data.categories.first { $0.name == "Education" }!
        XCTAssertEqual(store.flexibility(of: category), 0, "never trimmed")
    }

    func testMoreRestaurantsAndCarCosts() {
        let dining = ["JOE'S PIZZA BROADWAY", "LOS TACOS NO 1", "XI'AN FAMOUS FOODS", "THAI VILLA", "PHO BANG",
                      "PEKING DUCK HOUSE DIM SUM", "HALAL GUYS", "VAN LEEUWEN ICE CREAM", "RAISING CANES 123",
                      "KEENS STEAKHOUSE", "OSTERIA MORINI", "BLANK STREET COFFEE", "DOS TOROS TAQUERIA"]
        for payee in dining {
            XCTAssertEqual(BankSync.categorize(payee: payee, amount: -2_000, rules: []), "dining", payee)
        }
        let auto = ["SP+ PARKING 0412", "ICON PARKING SYSTEMS", "PARKMOBILE", "LAZ PARKING 22", "NYC DOT PARKING METER",
                    "MTA BRIDGES AND TUNNELS", "NJ TURNPIKE", "MIDTOWN AUTO BODY", "TAKE 5 OIL CHANGE",
                    "TESLA SERVICE CENTER", "DISCOUNT TIRE 1234", "MAIN ST GARAGE"]
        for payee in auto {
            XCTAssertEqual(BankSync.categorize(payee: payee, amount: -2_000, rules: []), "gas", payee)
        }
        XCTAssertEqual(BankSync.categorize(payee: "MTA*NYCT PAYGO", amount: -290, rules: []), "commute")
        XCTAssertNotEqual(BankSync.categorize(payee: "VANGUARD RETIREMENT", amount: -2_000, rules: []), "gas")
    }

    func testTripFundFillsMonthlyAndTripsDrawItDown() {
        let store = makeStore()
        for m in 8...9 {
            store.data.transactions.append(Transaction(id: "pay\(m)", accountId: "r", date: date(2026, m, 15),
                                                       amount: 300_000, payee: "Payroll", categoryId: "income"))
        }
        store.data.tripFund = TripFund(monthly: 30_000, start: date(2026, 8, 1))
        XCTAssertEqual(store.tripFundBalance(), 90_000, "Aug, Sep, Oct")
        store.saveTrip(Trip(id: "m", name: "Miami", start: date(2027, 1, 10), end: date(2027, 1, 14), budget: 250_000))
        store.data.transactions.append(Transaction(id: "f", accountId: "r", date: date(2026, 9, 20), amount: -82_000,
                                                   payee: "JetBlue", categoryId: "travel", tripId: "m"))
        XCTAssertEqual(store.tripFundBalance(), 8_000)
        // $1,680 left to cover, $80 in the fund, and $900 more coming (3 × $300)
        // before January: $700 short, so $234 a month on top of the $300.
        let need = store.tripFundNeed(store.data.trips[0])
        XCTAssertEqual(need?.covered, false)
        XCTAssertEqual(need?.perMonth, 23_400)
    }

    func testOverspendingAMonthMeansLessForTrips() {
        let store = makeStore()
        // August: $3,000 in, $600 groceries + $2,300 shopping = $100 left.
        store.data.transactions += [
            Transaction(id: "pay8", accountId: "r", date: date(2026, 8, 15), amount: 300_000, payee: "Payroll", categoryId: "income"),
            Transaction(id: "big", accountId: "r", date: date(2026, 8, 20), amount: -230_000, payee: "Best Buy", categoryId: "shopping"),
        ]
        store.data.tripFund = TripFund(monthly: 30_000, start: date(2026, 8, 1))
        // Aug adds $100 (all that was left), Sep adds $0 (no income), Oct adds the planned $300.
        XCTAssertEqual(store.tripFundBalance(), 40_000)
        XCTAssertEqual(store.tripFundShortMonths(), 2)
    }

    func testSafeToSpendKeepsSavingsAndTripsFirst() {
        let store = makeStore()
        store.data.tripFund = TripFund(monthly: 30_000, start: date(2026, 10, 1))
        store.data.plan = SavingsPlan(month: store.currentMonth, goal: 25_000, limits: [:])
        // $3,000 in; $130 groceries spent; no bills due; $550 kept → $2,320.
        XCTAssertEqual(store.setAside(in: store.currentMonth), 55_000)
        XCTAssertEqual(store.safeToSpend(in: store.currentMonth), 300_000 - 13_000 - 55_000)
    }

    func testATripIsPaidForFromFirstPurchaseUntilAfterIt() {
        let store = makeStore()
        store.saveTrip(Trip(id: "m", name: "Miami", start: date(2027, 1, 10), end: date(2027, 1, 14), budget: 250_000))
        store.data.transactions.append(Transaction(id: "f", accountId: "r", date: date(2026, 9, 20), amount: -82_000,
                                                   payee: "JetBlue", categoryId: "travel", tripId: "m"))
        let plan = store.tripSchedule(store.data.trips[0])!
        // September (flights) through February (the month after): 6 months.
        XCTAssertEqual(plan.perMonth, 41_666)
        XCTAssertEqual(store.tripSetAside(in: store.currentMonth), 41_666)
        XCTAssertEqual(store.tripSetAside(in: store.monthStart(date(2027, 3, 1))), 0, "done after February")
        // A fixed trip fund replaces the per-trip plan.
        store.data.tripFund = TripFund(monthly: 30_000, start: date(2026, 10, 1))
        XCTAssertEqual(store.tripSetAside(in: store.currentMonth), 30_000)
    }

    func testTransactionsTabFilters() {
        let store = makeStore()
        XCTAssertEqual(store.transactions(matching: "kroger", filter: .all).map(\.id), ["4", "3", "2", "1"])
        XCTAssertEqual(store.transactions(matching: "", filter: .transfers).map(\.id), ["8"])
        XCTAssertEqual(Set(store.transactions(matching: "", filter: .toCheck).map(\.id)), ["10", "11"])
        XCTAssertEqual(Set(store.transactions(matching: "", filter: .all, categoryId: "groceries", owner: .p2).map(\.id)),
                       ["2", "5", "6"])
        XCTAssertFalse(store.transactions(matching: "", filter: .all).contains { $0.accountId == "m" } == false,
                       "off-budget accounts still show; only hidden ones don't")
        store.setHidden("m", true)
        XCTAssertFalse(store.transactions(matching: "", filter: .all).contains { $0.accountId == "m" })
    }

    func testMonthPlanIsIncomeMinusBillsSavingsTripsThenSpending() {
        let store = makeStore()
        store.data.transactions.append(Transaction(id: "rent", accountId: "r", date: date(2026, 10, 1), amount: -150_000,
                                                   payee: "Rent", categoryId: "housing"))
        store.data.plan = SavingsPlan(month: store.currentMonth, goal: 25_000, limits: [:])
        store.data.tripFund = TripFund(monthly: 30_000, start: date(2026, 10, 1))
        let plan = store.monthPlan(store.currentMonth)
        XCTAssertEqual(plan.income, 300_000)
        XCTAssertEqual(plan.bills, 150_000)
        XCTAssertEqual(plan.toSpend, 300_000 - 150_000 - 25_000 - 30_000)
        XCTAssertEqual(plan.everydaySpent, 13_000, "groceries; rent is a bill")
        XCTAssertEqual(plan.leftToSpend, 95_000 - 13_000)
        let everyday = store.spentByOwner(in: store.currentMonth, everydayOnly: true)
        XCTAssertEqual(everyday.values.reduce(0, +), plan.everydaySpent, "per person matches Spent")
        XCTAssertFalse(store.topCategories(in: store.currentMonth).contains { $0.id == "housing" })

        // Limits bigger than what there is to spend get trimmed to fit.
        store.setLimit("groceries", 60_000); store.setLimit("shopping", 80_000)
        XCTAssertEqual(store.monthPlan(store.currentMonth).limitsOverBy, 45_000)
        let stillOver = store.fitLimitsToPlan(store.currentMonth)
        XCTAssertLessThan(stillOver, 45_000, "trimmed, though never more than 25% of a limit")
        XCTAssertLessThan(store.category("shopping")!.limit!, 80_000)
    }

    func testBillsCountAtLeastTheirUsualAmount() {
        let store = makeStore()
        // Electric: $120, $90, $150 the last three months; nothing paid yet in October.
        for (m, amount) in [(7, 12_000), (8, 9_000), (9, 15_000)] {
            store.data.transactions.append(Transaction(id: "e\(m)", accountId: "r", date: date(2026, m, 20),
                                                       amount: -amount, payee: "Con Ed", categoryId: "utilities"))
        }
        let line = store.billLines(store.currentMonth).first { $0.category.id == "utilities" }
        XCTAssertEqual(line?.paid, 0)
        // Con Ed is a known monthly bill still due; its latest bill ($150) beats the $120 usual.
        XCTAssertEqual(line?.stillToCome, 15_000, "planned before it's paid, at the higher of usual and the latest bill")
        XCTAssertEqual(store.monthPlan(store.currentMonth).bills, 15_000)
    }

    /// A stopped car payment leaves Car payment's usual even when it was
    /// stopped while sorted somewhere else, so only the other loan is held.
    func testAStoppedBillLeavesItsCategorysUsualWhereverItWasSorted() {
        let store = makeStore()  // October
        for m in [7, 8, 9] {
            store.data.transactions.append(Transaction(id: "s\(m)", accountId: "r", date: date(2026, m, 23),
                                                       amount: -40_000, payee: "Northline Auto Finance", categoryId: "carpayment"))
            store.data.transactions.append(Transaction(id: "a\(m)", accountId: "r", date: date(2026, m, 5),
                                                       amount: -60_000, payee: "Ally Auto", categoryId: "carpayment"))
        }
        let october = store.currentMonth
        let held = { store.billLines(october).first { $0.category.id == "carpayment" }?.expected ?? 0 }
        XCTAssertEqual(held(), 100_000, "both loans")

        // Stopped while the bill was sorted as a loan; its payments are in Car payment.
        store.data.stoppedBills = [StoppedBill(id: BudgetStore.payeeKey("Ally Auto"), name: "Ally Auto",
                                               categoryId: "loans", amount: 60_000, from: october)]
        XCTAssertEqual(held(), 40_000, "only the other loan is held")
        XCTAssertEqual(store.stoppedIn("carpayment", before: october).first?.share, 60_000, "shown on the category page")
        XCTAssertTrue(store.stoppedIn("utilities", before: october).isEmpty)
    }

    /// A stopped loan whose payments read differently and vary a little
    /// ("HARBOR BANK AUTO PMT", $700–$702): all of them leave the usual.
    func testAStoppedLoanLeavesTheUsualUnderAnyWordingOrPrice() {
        let store = makeStore()  // October
        let wording = ["HARBOR BANK AUTO PMT", "Harbor Bank", "HARBOR BANK DEALER SVC"]
        for (i, m) in [7, 8, 9].enumerated() {
            store.data.transactions.append(Transaction(id: "s\(m)", accountId: "r", date: date(2026, m, 23),
                                                       amount: -40_000, payee: "Northline Auto Finance", categoryId: "carpayment"))
            store.data.transactions.append(Transaction(id: "w\(m)", accountId: "r", date: date(2026, m, 5),
                                                       amount: -(70_000 + i * 100), payee: wording[i], categoryId: "carpayment"))
        }
        let october = store.currentMonth
        // Stopped the way you would: the loan Upside found.
        // (Whether the three wordings read as one bill or not, stopping it
        // has to leave every one of them out.)
        if let wf = store.recurringCharges().first(where: { BudgetStore.companyWord($0.name) == "harbor" }) {
            store.stopBill(wf, lastPayment: nil)
        } else {
            store.data.stoppedBills = [StoppedBill(id: BudgetStore.payeeKey("Harbor Bank"), name: "Harbor Bank",
                                                   categoryId: "carpayment", amount: 70_000, from: october)]
        }
        let line = store.billLines(october).first { $0.category.id == "carpayment" }
        XCTAssertEqual(line?.usual, 40_000, "every payment of the stopped loan is out of the usual")
        XCTAssertEqual(line?.expected, 40_000, "only the other loan is held")
        // Every screen's usual agrees: Plan, limits, essentials and the category page.
        XCTAssertEqual(store.averageSpent("carpayment", before: october), 40_000)
        XCTAssertEqual(store.billBreakdown("carpayment").usual, 40_000)
        XCTAssertEqual(store.monthPlan(october).bills, store.billLines(october).reduce(0) { $0 + $1.expected })
        // The months before it stopped keep it.
        XCTAssertEqual(store.averageSpent("carpayment", before: store.month(-1, from: october)),
                       store.averageSpentIncludingStopped("carpayment", before: store.month(-1, from: october)))
    }

    /// Stopping a subscription lowers its category's usual right
    /// away, so suggested limits and Plan stop budgeting for it.
    func testAStoppedSubscriptionLeavesItsCategorysUsualEverywhere() {
        let store = makeStore()  // October
        for m in [7, 8, 9] {
            store.data.transactions.append(Transaction(id: "n\(m)", accountId: "r", date: date(2026, m, 8),
                                                       amount: -1_799, payee: "Netflix", categoryId: "subscriptions"))
            store.data.transactions.append(Transaction(id: "p\(m)", accountId: "r", date: date(2026, m, 12),
                                                       amount: -1_199, payee: "Spotify", categoryId: "subscriptions"))
        }
        let october = store.currentMonth
        XCTAssertEqual(store.averageSpent("subscriptions", before: october), 2_998)
        let netflix = store.recurringCharges().first { $0.name == "Netflix" }!
        store.stopBill(netflix, afterThisMonth: false)
        XCTAssertEqual(store.averageSpent("subscriptions", before: october), 1_199, "only Spotify")
        let category = store.category("subscriptions")!
        XCTAssertEqual(store.limitFromAverage(category), 2_000, "Use my averages: Spotify, rounded up to $10")
    }

    func testStoppingABillFreesItsMoneyRightAway() {
        let store = makeStore()
        for (m, amount) in [(7, 12_000), (8, 9_000), (9, 15_000)] {
            store.data.transactions.append(Transaction(id: "e\(m)", accountId: "r", date: date(2026, m, 20),
                                                       amount: -amount, payee: "Con Ed", categoryId: "utilities"))
        }
        let october = store.currentMonth
        let before = store.monthPlan(october)
        let bill = store.recurringCharges().first { $0.name == "Con Ed" }!
        XCTAssertFalse(bill.paidThisMonth)

        // After this month's payment: October still counts it.
        store.stopBill(bill, afterThisMonth: true)
        XCTAssertEqual(store.monthPlan(october).bills, before.bills)
        XCTAssertEqual(store.stoppedBills.first?.from, store.month(1, from: october))

        // It already stopped: October doesn't expect it, and its usual is gone
        // now, not three months from now.
        store.stopBill(bill, afterThisMonth: false)
        XCTAssertFalse(store.recurringCharges().contains { $0.name == "Con Ed" })
        XCTAssertEqual(store.monthPlan(october).bills, before.bills - 15_000)
        XCTAssertEqual(store.monthPlan(october).toSpend, before.toSpend + 15_000)

        // Restart puts it back.
        store.restartBill(bill.id)
        XCTAssertEqual(store.monthPlan(october).bills, before.bills)

        // A stopped bill that charges again is back on its own.
        store.stopBill(bill, afterThisMonth: false)
        store.data.transactions.append(Transaction(id: "e10", accountId: "r", date: date(2026, 10, 14),
                                                   amount: -12_000, payee: "Con Ed", categoryId: "utilities"))
        XCTAssertTrue(store.stoppedBills.isEmpty)
        XCTAssertTrue(store.recurringCharges().contains { $0.name == "Con Ed" })
    }

    func testABillCanStopInAMonthYouPick() {
        let store = makeStore()
        for (m, amount) in [(7, 12_000), (8, 12_000), (9, 12_000)] {
            store.data.transactions.append(Transaction(id: "e\(m)", accountId: "r", date: date(2026, m, 20),
                                                       amount: -amount, payee: "Con Ed", categoryId: "utilities"))
        }
        let october = store.currentMonth
        let bill = store.recurringCharges().first { $0.name == "Con Ed" }!
        let december = store.month(2, from: october)
        store.stopBill(bill, lastPayment: december)
        XCTAssertEqual(store.lastPayment(bill.id), december)
        XCTAssertTrue(store.recurringCharges().contains { $0.name == "Con Ed" }, "still due until then")
        XCTAssertEqual(store.billLines(october).first { $0.category.id == "utilities" }?.expected, 12_000)
        XCTAssertEqual(store.stoppedBills.first?.from, store.month(3, from: october), "it stops counting in January")
        XCTAssertEqual(store.stoppedShare("utilities", before: december), 0, "December still counts it")
    }

    func testALateBillAsksWhetherItEnded() {
        let store = makeStore()   // today: Oct 15
        for (m, d) in [(7, 1), (8, 1), (9, 1)] {
            store.data.transactions.append(Transaction(id: "n\(m)", accountId: "r", date: date(2026, m, d),
                                                       amount: -1_549, payee: "Netflix", categoryId: "subscriptions"))
        }
        // Last charged Sep 1: six weeks without one by Oct 15.
        let missed = store.missedBills()
        XCTAssertEqual(missed.map(\.name), ["Netflix"])
        XCTAssertTrue(store.attention().contains(.billMissed(id: missed[0].id)))

        // Not yet: it stops asking this month.
        store.answerMissedBill(missed[0], ended: false)
        XCTAssertTrue(store.missedBills().isEmpty)
        store.data.billsKept = nil

        // It ended: stopped from this month.
        store.answerMissedBill(missed[0], ended: true)
        XCTAssertTrue(store.missedBills().isEmpty)
        XCTAssertEqual(store.stoppedBills.first?.from, store.currentMonth)

        // A bill paid on time never asks.
        XCTAssertFalse(store.missedBills().contains { $0.name == "Con Ed" })
    }

    func testTripsShareOneFundAndSayWhatMoreAMonthItNeeds() {
        // Today is Oct 15. $300 a month into the fund from October; Aruba
        // ($8,000, $2,133 already paid from the fund) starts in late January.
        let store = makeStore()
        store.data.tripFund = TripFund(monthly: 30_000, start: date(2026, 10, 1))
        store.data.trips = [
            Trip(id: "aruba", name: "Aruba", start: date(2027, 1, 24), end: date(2027, 1, 28), budget: 800_000),
            Trip(id: "ski", name: "Ski", start: date(2027, 3, 10), end: date(2027, 3, 14), budget: 50_000),
        ]
        store.data.transactions.append(Transaction(id: "flight", accountId: "r", date: date(2026, 10, 10),
                                                   amount: -213_300, payee: "JetBlue", categoryId: "travel", tripId: "aruba"))
        XCTAssertEqual(store.tripFundBalance(), 30_000 - 213_300, "October's $300 in, the flight out")
        let outlook = store.tripOutlook()
        XCTAssertEqual(outlook.map(\.trip.id), ["aruba", "ski"], "soonest first")
        // Aruba: $5,867 still to pay; the fund is $1,833 short and adds $900
        // before January, so $6,800 more over 3 months: $2,267 a month.
        XCTAssertEqual(outlook[0].remaining, 586_700)
        XCTAssertEqual(outlook[0].monthsLeft, 3)
        XCTAssertEqual(outlook[0].extraPerMonth, 226_700, "on top of the $300, rounded up to whole dollars")
        // Ski can't count money already promised to Aruba.
        XCTAssertEqual(outlook[1].extraPerMonth, 134_000)
        XCTAssertEqual(store.tripFundNeed(store.data.trips[0])?.covered, false)
    }

    func testAFundThatCoversTheFirstTripOnlyHasTheRestForTheNext() {
        let store = makeStore()
        store.data.tripFund = TripFund(monthly: 30_000, start: date(2026, 10, 1), startingBalance: 1_000_000)
        store.data.trips = [
            Trip(id: "a", name: "Soon", start: date(2026, 12, 5), end: date(2026, 12, 8), budget: 300_000),
            Trip(id: "b", name: "Later", start: date(2027, 3, 5), end: date(2027, 3, 8), budget: 900_000),
        ]
        let outlook = store.tripOutlook()
        XCTAssertEqual(outlook[0].extraPerMonth, 0, "$10,300 now covers $3,000")
        // $10,300 + $1,500 by March − $3,000 for the first = $8,800 for $9,000.
        XCTAssertEqual(outlook[1].extraPerMonth, 4_000)
        XCTAssertEqual(store.tripFundNeed(store.data.trips[0])?.covered, true)
        // Trips off: nothing to judge.
        store.data.tripsOff = true
        XCTAssertTrue(store.tripOutlook().isEmpty)
    }

    func testABillPaidUnderAnotherNameCountsAsPaid() {
        let store = makeStore()   // today: Oct 15
        for m in 7...9 {
            store.data.transactions.append(Transaction(id: "v\(m)", accountId: "r", date: date(2026, m, 3),
                                                       amount: -23_000, payee: "VEOLIA NJ PMT", categoryId: "utilities"))
        }
        XCTAssertEqual(store.recurringCharges().first { $0.name == "VEOLIA NJ PMT" }?.paidThisMonth, false)
        // October's came through worded differently.
        store.data.transactions.append(Transaction(id: "v10", accountId: "a", date: date(2026, 10, 4),
                                                   amount: -23_063, payee: "VEOLIA WATER NEW YORK INC", categoryId: "utilities"))
        let bill = store.recurringCharges().first { $0.name == "VEOLIA NJ PMT" }
        XCTAssertEqual(bill?.paidThisMonth, true)
        XCTAssertNil(bill?.dueDate)
        XCTAssertEqual(store.billLines(store.currentMonth).first { $0.category.id == "utilities" }?.stillToCome, 0)
    }

    func testABillPaidThroughBillPayInItsCategoryForAboutItsAmountCountsAsPaid() {
        let store = makeStore()
        for m in 7...9 {
            store.data.transactions.append(Transaction(id: "v\(m)", accountId: "r", date: date(2026, m, 3),
                                                       amount: -23_000, payee: "VEOLIA NJ PMT", categoryId: "utilities"))
        }
        store.data.transactions.append(Transaction(id: "bp", accountId: "r", date: date(2026, 10, 5),
                                                   amount: -24_000, payee: "ONLINE BILL PAY 88812", categoryId: "utilities"))
        XCTAssertEqual(store.recurringCharges().first { $0.name == "VEOLIA NJ PMT" }?.paidThisMonth, true)
    }

    func testAShirtIsntAWaterBill() {
        let store = makeStore()
        for m in 7...9 {
            store.data.transactions.append(Transaction(id: "w\(m)", accountId: "r", date: date(2026, m, 3),
                                                       amount: -6_000, payee: "AMERICAN WATER CO", categoryId: "utilities"))
        }
        store.data.transactions.append(Transaction(id: "shirt", accountId: "r", date: date(2026, 10, 2),
                                                   amount: -2_500, payee: "AMERICAN EAGLE", categoryId: "shopping"))
        XCTAssertEqual(store.recurringCharges().first { $0.name == "AMERICAN WATER CO" }?.paidThisMonth, false)
    }

    func testABillYouSayIsPaidStopsBeingDue() {
        let store = makeStore()
        for m in 7...9 {
            store.data.transactions.append(Transaction(id: "v\(m)", accountId: "r", date: date(2026, m, 3),
                                                       amount: -23_000, payee: "VEOLIA NJ PMT", categoryId: "utilities"))
        }
        let before = store.monthPlan(store.currentMonth)
        let bill = store.recurringCharges().first { $0.name == "VEOLIA NJ PMT" }!
        store.markBillPaid(bill.id)
        XCTAssertEqual(store.recurringCharges().first { $0.id == bill.id }?.paidThisMonth, true)
        XCTAssertEqual(store.monthPlan(store.currentMonth).bills, before.bills - 23_000, "its money is free again")
        XCTAssertFalse(store.missedBills().contains { $0.id == bill.id })
    }

    func testUtilitiesThatVaryAreDoneOnceTheUsualBillsArePaid() {
        let store = makeStore()   // today: Oct 15
        // Con Edison swings with the season ($900, $600, $300); Veolia is $200.
        for (m, amount) in [(7, 90_000), (8, 60_000), (9, 30_000)] {
            store.data.transactions.append(Transaction(id: "c\(m)", accountId: "r", date: date(2026, m, 5),
                                                       amount: -amount, payee: "CON EDISON", categoryId: "utilities"))
            store.data.transactions.append(Transaction(id: "v\(m)", accountId: "r", date: date(2026, m, 10),
                                                       amount: -20_000, payee: "VEOLIA", categoryId: "utilities"))
        }
        // October: both came, lower than usual.
        store.data.transactions.append(Transaction(id: "c10", accountId: "r", date: date(2026, 10, 5),
                                                   amount: -25_000, payee: "CON EDISON", categoryId: "utilities"))
        store.data.transactions.append(Transaction(id: "v10", accountId: "r", date: date(2026, 10, 10),
                                                   amount: -15_000, payee: "VEOLIA", categoryId: "utilities"))
        let conEd = store.recurringCharges().first { $0.name == "CON EDISON" }
        XCTAssertNotNil(conEd, "a bill, whatever it comes to")
        XCTAssertNil(conEd?.priceIncrease, "a utility going up and down isn't a price increase")
        XCTAssertEqual(conEd?.isSubscription, false)
        XCTAssertFalse(store.missedBills().contains { $0.name == "CON EDISON" }, "it came this month")
        let line = store.billLines(store.currentMonth).first { $0.category.id == "utilities" }!
        XCTAssertEqual(line.usual, 80_000)
        XCTAssertEqual(line.paid, 40_000)
        XCTAssertEqual(line.stillToCome, 0, "the same two bills came: nothing more is held")
        // What the category shows when you open it.
        let breakdown = store.billBreakdown("utilities")
        XCTAssertEqual(Set(breakdown.items.map(\.bill.name)), ["CON EDISON", "VEOLIA"])
        XCTAssertEqual(breakdown.items.first { $0.bill.name == "CON EDISON" }?.paid, 25_000)
        XCTAssertEqual(breakdown.knownUsual, 80_000)
        XCTAssertTrue(breakdown.others.isEmpty)
        XCTAssertEqual(breakdown.line?.stillToCome, 0)
    }

    func testABillsCategoryYouSayIsAllPaidStopsHolding() {
        let store = makeStore()
        // Irregular water charges, no pattern Upside can call a bill.
        store.data.transactions += [
            Transaction(id: "w1", accountId: "r", date: date(2026, 7, 3), amount: -30_000, payee: "TOWN WATER", categoryId: "utilities"),
            Transaction(id: "w2", accountId: "r", date: date(2026, 9, 25), amount: -60_000, payee: "CITY GAS CO", categoryId: "utilities"),
        ]
        let before = store.billLines(store.currentMonth).first { $0.category.id == "utilities" }
        XCTAssertEqual(before?.stillToCome, 30_000, "its usual is held")
        let breakdown = store.billBreakdown("utilities")
        XCTAssertTrue(breakdown.items.isEmpty, "no regular bill recognized")
        XCTAssertTrue(breakdown.others.isEmpty, "nothing charged yet this month")
        store.markBillCategoryDone("utilities")
        XCTAssertNil(store.billLines(store.currentMonth).first { $0.category.id == "utilities" }, "nothing held, nothing paid")
    }

    func testNewSubscriptionsAndPriceIncreasesAreAskedOnce() {
        let store = makeStore()
        func add(_ payee: String, _ m: Int, _ d: Int, _ cents: Cents) {
            store.data.transactions.append(Transaction(id: "\(payee)\(m)", accountId: "r", date: date(2026, m, d),
                                                       amount: -cents, payee: payee, categoryId: "subscriptions"))
        }
        for m in 7...9 { add("Netflix", m, 8, 1_549) }
        add("Netflix", 10, 8, 1_799)                     // up $2.50
        for m in 8...9 { add("Peacock", m, 22, 799) }    // new
        let asked = store.subscriptionQuestions().map(\.name)
        XCTAssertEqual(asked, ["Netflix", "Peacock"], "the increase first")
        XCTAssertTrue(store.attention().contains(.subscription(id: store.subscriptionQuestions()[0].id)))

        // Keep Netflix at $17.99: not asked again...
        store.keepSubscription(store.subscriptionQuestions()[0])
        XCTAssertEqual(store.subscriptionQuestions().map(\.name), ["Peacock"])
        // A later price is a different question.
        var later = store.recurringCharges().first { $0.name == "Netflix" }!
        later.amount = 1_999
        XCTAssertNotEqual(BudgetStore.subscriptionKey(later), BudgetStore.subscriptionKey(store.recurringCharges().first { $0.name == "Netflix" }!))

        // "I'm cancelling it" ends the question too.
        let peacock = store.subscriptionQuestions()[0]
        store.stopBill(peacock, afterThisMonth: true)
        XCTAssertTrue(store.subscriptionQuestions().isEmpty)
        XCTAssertFalse(store.attention().contains { if case .subscription = $0 { return true } else { return false } })
    }

    /// Apple's minimum for text: 4.5:1 against what it sits on (WCAG AA).
    func testEveryTextColorReadsAtAppleContrast() {
        func channel(_ hex: UInt32, _ shift: UInt32) -> Double {
            let c = Double((hex >> shift) & 0xFF) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        func luminance(_ hex: UInt32) -> Double {
            let r = 0.2126 * channel(hex, 16)
            let g = 0.7152 * channel(hex, 8)
            let b = 0.0722 * channel(hex, 0)
            return r + g + b
        }
        func contrast(_ a: UInt32, _ b: UInt32) -> Double {
            let (x, y) = (luminance(a), luminance(b))
            return (max(x, y) + 0.05) / (min(x, y) + 0.05)
        }
        func blend(_ fg: UInt32, on bg: UInt32, _ alpha: Double) -> UInt32 {
            var out: UInt32 = 0
            for shift: UInt32 in [16, 8, 0] {
                let f = Double((fg >> shift) & 0xFF)
                let b = Double((bg >> shift) & 0xFF)
                out |= UInt32(f * alpha + b * (1 - alpha)) << shift
            }
            return out
        }
        let lightBackgrounds: [UInt32] = [0xFFFFFF, 0xF2F2F7]   // rows, grouped list
        let darkBackgrounds: [UInt32] = [0x000000, 0x1C1C1E, 0x2C2C2E]
        for (name, hex) in [("accent", Theme.accentHex), ("warning", Theme.warningHex), ("over", Theme.overHex)] {
            for bg in lightBackgrounds {
                XCTAssertGreaterThanOrEqual(contrast(hex.light, bg), 4.5, "\(name) on \(String(bg, radix: 16))")
            }
            for bg in darkBackgrounds {
                XCTAssertGreaterThanOrEqual(contrast(hex.dark, bg), 4.5, "\(name) (dark) on \(String(bg, radix: 16))")
            }
        }
        // White text on cards, including the 85% captions (Balance, Owed),
        // checked at the lightest corner of each gradient.
        let tops: [UInt32] = Theme.cardHex.map(\.0) + [Theme.heroHex[0]]
        for top in tops {
            XCTAssertGreaterThanOrEqual(contrast(blend(0xFFFFFF, on: top, 0.82), top), 4.5,
                                        "white on \(String(top, radix: 16))")
        }
    }

    func testBankLogosComeFromTheBanksOwnSite() {
        XCTAssertEqual(BankLogo.host("https://www.chase.com/"), "chase.com")
        XCTAssertEqual(BankLogo.host("www.ally.com"), "ally.com")
        XCTAssertNil(BankLogo.host(""))
        XCTAssertNil(BankLogo.host("Chase"), "a name isn't a web address")
        // The connection's address wins; a known bank's name is the fallback.
        XCTAssertEqual(BankLogo.site(institution: "Chase", domain: "https://chase.com"), "chase.com")
        XCTAssertEqual(BankLogo.site(institution: "Bank of America", domain: nil), "bankofamerica.com")
        XCTAssertEqual(BankLogo.site(institution: "BofA", domain: nil), "bankofamerica.com")
        XCTAssertNil(BankLogo.site(institution: "Hometown Credit Union", domain: nil), "unknown: the letter badge")
    }

    func testFindsSubscriptionsByPattern() {
        let store = makeStore()
        for (m, d) in [(8, 3), (9, 4), (10, 3)] {
            store.data.transactions.append(Transaction(id: "z\(m)", accountId: "r", date: date(2026, m, d), amount: -1_299,
                                                       payee: "ZZQ MEDIA LLC", categoryId: "shopping", autoSort: "hunch"))
        }
        // A breakfast spot: monthly-ish but the amount changes. Stays in Dining.
        for (m, amount) in [(8, 1_450), (9, 1_380), (10, 1_520)] {
            store.data.transactions.append(Transaction(id: "l\(m)", accountId: "r", date: date(2026, m, 6), amount: -amount,
                                                       payee: "LENNYS BAGELS", categoryId: "dining", autoSort: "sure"))
        }
        // You put this one in Shopping yourself (no autoSort): left alone.
        for m in 8...10 {
            store.data.transactions.append(Transaction(id: "y\(m)", accountId: "r", date: date(2026, m, 9), amount: -999,
                                                       payee: "YARN CLUB", categoryId: "shopping"))
        }
        XCTAssertEqual(store.detectSubscriptions(), 3)
        XCTAssertEqual(store.data.transactions.first { $0.id == "z9" }?.categoryId, "subscriptions")
        XCTAssertTrue(store.toCheck.contains { $0.id == "z10" }, "shows in Check these")
        XCTAssertEqual(store.data.transactions.first { $0.id == "l9" }?.categoryId, "dining")
        XCTAssertEqual(store.data.transactions.first { $0.id == "y9" }?.categoryId, "shopping")
        XCTAssertEqual(BankSync.categorize(payee: "APPLE MUSIC", amount: -1_099, rules: []), "subscriptions")
    }

    func testPrioritiesComeFirstAndLimitsFollow() {
        let store = makeStore()
        // Shopping has been $1,200 a month; groceries come from makeStore.
        for m in 7...9 {
            store.data.transactions.append(Transaction(id: "sh\(m)", accountId: "r", date: date(2026, m, 10), amount: -120_000,
                                                       payee: "Target", categoryId: "shopping"))
        }
        store.data.priorities = Priorities(savings: 100_000, cardPaydown: 30_000)
        let plan = store.monthPlan(store.currentMonth)
        XCTAssertEqual(plan.toSpend, 300_000 - 100_000 - 30_000, "income − savings − card paydown")
        // Habit says $1,200 shopping + $700 groceries = $1,900, more than the $1,700 to spend.
        store.setLimitsToPlan(store.currentMonth)
        let shopping = store.category("shopping")!.limit!
        XCTAssertLessThan(shopping, 120_000, "shopping is trimmed")
        XCTAssertLessThanOrEqual(store.monthPlan(store.currentMonth).everydayLimits, plan.toSpend)
        XCTAssertGreaterThan(store.category("groceries")!.limit!, 60_000, "groceries trimmed far less than shopping")
        let recommended = store.recommendedLimits(toSpend: 170_000)
        XCTAssertLessThanOrEqual(recommended.values.reduce(0, +), 170_000)
        XCTAssertGreaterThanOrEqual(store.recommendedLimits(toSpend: 0)["shopping"]!, 90_000, "never cut more than 25% in a month")
        XCTAssertLessThan(store.recommendedLimits(toSpend: 0, cap: 0.5)["shopping"]!, 90_000, "cutting deeper goes past 25%")
        XCTAssertEqual(store.recommendedLimits(toSpend: 1_000_000)["shopping"], 120_000, "room to spare: usual stays")
    }

    func testBusinessExpensesStayOutOfTheBudgetUntilPaidBack() {
        let store = makeStore()
        store.data.transactions += [
            Transaction(id: "hotel", accountId: "r", date: date(2026, 10, 7), amount: -42_000, payee: "Marriott", categoryId: "travel"),
            Transaction(id: "lunch", accountId: "r", date: date(2026, 10, 8), amount: -8_000, payee: "Client Lunch", categoryId: "dining"),
            Transaction(id: "back", accountId: "r", date: date(2026, 10, 12), amount: 42_000, payee: "EXPENSIFY INC REIMB", categoryId: "income"),
        ]
        let spentBefore = store.totalSpent(in: store.currentMonth)
        let incomeBefore = store.income(in: store.currentMonth)
        store.setBusiness("hotel", true)
        store.setBusiness("lunch", true)
        XCTAssertTrue(BudgetStore.looksLikeReimbursement(store.data.transactions.first { $0.id == "back" }!))
        store.setBusiness("back", true)
        XCTAssertEqual(store.totalSpent(in: store.currentMonth), spentBefore - 8_000, "lunch leaves Dining")
        XCTAssertEqual(store.income(in: store.currentMonth), incomeBefore - 42_000, "a reimbursement isn't income")
        XCTAssertEqual(store.businessOwed, 8_000, "hotel paid back; lunch still owed")
        XCTAssertEqual(store.transactions(matching: "", filter: .business).count, 3)
    }

    func testPlannedIncomeAndWhenMoreComesIn() throws {
        let store = makeStore()  // $3,000 has come in this month
        for m in 7...9 {
            store.data.transactions.append(Transaction(id: "pay\(m)", accountId: "r", date: date(2026, m, 15),
                                                       amount: 300_000, payee: "Payroll", categoryId: "income"))
        }
        XCTAssertEqual(store.averageIncome(before: store.currentMonth), 300_000)
        store.data.priorities = Priorities(plannedIncome: 400_000)
        XCTAssertEqual(store.monthPlan(store.currentMonth).income, 400_000, "the income you entered wins, even above usual")
        store.data.priorities = Priorities(plannedIncome: 250_000)
        let plan = store.monthPlan(store.currentMonth)
        XCTAssertEqual(plan.income, 250_000, "more came in than planned; the extra waits for a job")
        XCTAssertEqual(plan.extraIncome, 50_000)
        XCTAssertEqual(plan.aboveIncomePlan, 50_000)
        // Plans saved before planned income existed still load.
        let old = #"{"savings":100000,"cardPaydown":50000}"#
        XCTAssertNil(try JSONDecoder().decode(Priorities.self, from: Data(old.utf8)).plannedIncome)
    }

    func testNotABillHidesItAndUndoesAPatternGuess() {
        let store = makeStore()
        for (m, d) in [(8, 3), (9, 4), (10, 3)] {
            store.data.transactions.append(Transaction(id: "z\(m)", accountId: "r", date: date(2026, m, d), amount: -1_299,
                                                       payee: "ZZQ MEDIA LLC", categoryId: "shopping", autoSort: "hunch"))
        }
        store.detectSubscriptions()
        XCTAssertTrue(store.recurringCharges().contains { $0.id == "zzq media" })
        store.dismissRecurring("zzq media")
        XCTAssertFalse(store.recurringCharges().contains { $0.id == "zzq media" })
        XCTAssertNotEqual(store.data.transactions.first { $0.id == "z9" }?.categoryId, "subscriptions")
        XCTAssertEqual(store.detectSubscriptions(), 0, "stays dismissed")
        store.restoreRecurring("zzq media")
        XCTAssertTrue(store.recurringCharges().contains { $0.id == "zzq media" })
    }

    func testLiquorStoresAreGroceriesAndLiquor() {
        for payee in ["TOTAL WINE & MORE 1204", "UPTOWN WINE & SPIRITS", "ASTOR WINES", "JOE'S LIQUOR STORE", "DRIZLY"] {
            XCTAssertEqual(BankSync.categorize(payee: payee, amount: -4_500, rules: []), "groceries", payee)
        }
        XCTAssertEqual(BankSync.categorize(payee: "THE PEOPLES WINE BAR", amount: -6_000, rules: []), "dining", "a wine bar is still a bar")
        XCTAssertEqual(Category.defaults.first { $0.id == "groceries" }?.name, "Groceries & Liquor")
    }

    func testHomeFitnessAndPetsForCityOwners() {
        for (payee, category) in [("THE HOME DEPOT #6177", "home"), ("BROOKLYN PLUMBING CO", "home"), ("TASKRABBIT", "home"),
                                  ("WEST ELM 112", "home"), ("EQUINOX 74TH ST", "fitness"), ("CLASSPASS", "fitness"),
                                  ("ROVER.COM DOG WALK", "pets"), ("PARK SLOPE OWNERS CORP", "housing"),
                                  ("COMMON CHARGES 4B", "housing"), ("CHASE MONTHLY MAINTENANCE FEE", "bankfees")] {
            XCTAssertEqual(BankSync.categorize(payee: payee, amount: -5_000, rules: []), category, payee)
        }
        var data = BudgetData()
        data.categories = data.categories.map { c in var c = c; if c.id == "kids" { c.name = "Kids & Pets" }; return c }
        data.categories.append(Category(id: "fitness-1a", name: "Fitness", group: "Everyday"))
        data.transactions = [
            Transaction(id: "v", accountId: "x", date: date(2026, 10, 1), amount: -9_000, payee: "BANFIELD PET HOSPITAL", categoryId: "kids"),
            Transaction(id: "t", accountId: "x", date: date(2026, 10, 1), amount: -3_000, payee: "TOYS R US", categoryId: "kids"),
            Transaction(id: "g", accountId: "x", date: date(2026, 10, 1), amount: -2_500, payee: "MY GYM", categoryId: "fitness-1a"),
        ]
        BudgetStore.splitKidsAndPets(&data)
        XCTAssertEqual(data.categories.first { $0.id == "kids" }?.name, "Kids")
        XCTAssertEqual(data.transactions.map { $0.categoryId }, ["pets", "kids", "fitness"])
        XCTAssertNil(data.categories.first { $0.id == "fitness-1a" })
    }

    func testEmptyQuietAccountsTuckAway() {
        let store = makeStore()
        store.data.accounts.append(Account(id: "old", name: "Old Savings", institution: "Ally", kind: .savings, balance: 0))
        XCTAssertTrue(store.emptyAccounts.contains { $0.id == "old" })
        XCTAssertFalse(store.activeAccounts.contains { $0.id == "old" })
        // Used again: back in the list.
        store.data.transactions.append(Transaction(id: "o", accountId: "old", date: date(2026, 10, 10), amount: 5_000,
                                                   payee: "Transfer", isTransfer: true))
        XCTAssertTrue(store.activeAccounts.contains { $0.id == "old" })
    }
    // MARK: Income, trips, alerts

    func testIncomeAndLeftOver() {
        let store = makeStore()
        let month = store.currentMonth
        XCTAssertEqual(store.income(in: month), 300_000)
        XCTAssertEqual(store.leftOver(in: month), 300_000 - store.totalSpent(in: month, includeTrips: true))
    }

    func testTripPurchasesLeaveTheirCategoryButStillCountAsSpent() {
        let store = makeStore()
        let month = store.currentMonth
        let before = store.totalSpent(in: month, includeTrips: true)
        store.saveTrip(Trip(id: "t", name: "Miami", start: date(2026, 10, 2), end: date(2026, 10, 4)))
        store.setTrip("4", "t")
        XCTAssertEqual(store.spent("groceries", in: month), 3_000)
        XCTAssertEqual(store.totalSpent(in: month, includeTrips: true), before)
    }

    func testPurchasesDuringTripSkipRefundsTransfersAndOffBudget() {
        let store = makeStore()
        let trip = Trip(id: "t", name: "Miami", start: date(2026, 10, 2), end: date(2026, 10, 4))
        XCTAssertEqual(Set(store.purchasesDuring(trip).map(\.id)), ["4", "5"])
        store.saveTrip(trip)
        store.tagPurchases(["4", "5"], to: "t")
        XCTAssertTrue(store.purchasesDuring(trip).isEmpty)
    }

    func testLimitAlertsFireOncePerLevel() {
        let store = makeStore()
        store.setLimit("groceries", 15_000) // $130 of $150 = 86%
        let first = store.pendingLimitAlerts()
        XCTAssertEqual(first.map(\.percent), [80])
        store.markAlertsSent(first.map(\.key))
        XCTAssertTrue(store.pendingLimitAlerts().isEmpty)

        store.setLimit("groceries", 12_000) // now over
        let over = store.pendingLimitAlerts()
        XCTAssertEqual(over.map(\.percent), [100])
        XCTAssertEqual(over.first?.left, -1_000)
        store.markAlertsSent(over.map(\.key))
        XCTAssertTrue(store.pendingLimitAlerts().isEmpty)
    }

    func testWeeklySummaryIsSundayEveningOnce() {
        let sunday6pm = calendar.date(from: DateComponents(year: 2026, month: 10, day: 18, hour: 18))!
        let sundayNoon = calendar.date(from: DateComponents(year: 2026, month: 10, day: 18, hour: 12))!
        XCTAssertTrue(Alerts.isSummaryDue(now: sunday6pm, calendar: calendar, last: nil))
        XCTAssertFalse(Alerts.isSummaryDue(now: sundayNoon, calendar: calendar, last: nil))
        XCTAssertFalse(Alerts.isSummaryDue(now: sunday6pm, calendar: calendar, last: sunday6pm.addingTimeInterval(-3600)))
        XCTAssertTrue(Alerts.isSummaryDue(now: sunday6pm, calendar: calendar, last: sunday6pm.addingTimeInterval(-7 * 86_400)))
    }

    func testNotABillMovesSpendingToEverydayAndItsABillMovesItBack() {
        let store = makeStore()
        for m in 7...10 {
            store.data.transactions.append(Transaction(id: "z\(m)", accountId: "r", date: date(2026, m, 3), amount: -4_000,
                                                       payee: "ZEN STREAM", categoryId: "subscriptions", autoSort: "sure"))
        }
        let billsBefore = store.monthPlan(store.currentMonth).bills
        let key = BudgetStore.payeeKey("ZEN STREAM")
        store.dismissRecurring(key)
        let moved = store.data.transactions.filter { $0.payee == "ZEN STREAM" }
        XCTAssertTrue(moved.allSatisfy { $0.categoryId != nil && !store.billCategoryIds.contains($0.categoryId!) })
        XCTAssertTrue(moved.allSatisfy(\.isHunch), "shows in Check these to confirm the new category")
        XCTAssertLessThan(store.monthPlan(store.currentMonth).bills, billsBefore, "bills total drops")

        // A later sync that files it under Subscriptions again is corrected.
        store.data.transactions.append(Transaction(id: "z11", accountId: "r", date: date(2026, 10, 20), amount: -4_000,
                                                   payee: "ZEN STREAM", categoryId: "subscriptions", autoSort: "sure"))
        BudgetStore.keepNotBillsOutOfBills(&store.data)
        XCTAssertNotEqual(store.data.transactions.first { $0.id == "z11" }?.categoryId, "subscriptions")

        // "It's a bill" from Transactions undoes it.
        _ = store.markAsBill("z10", as: "subscriptions")
        XCTAssertFalse((store.data.notRecurring ?? []).contains(key))
        XCTAssertEqual(store.data.transactions.first { $0.id == "z10" }?.categoryId, "subscriptions")
    }

    func testOneStoreBillingSeveralThingsFindsEachSubscription() {
        let store = makeStore()
        for m in 6...9 {
            // Apple: iCloud $2.99 on the 4th and Apple One $19.95 on the 12th.
            store.data.transactions.append(Transaction(id: "ic\(m)", accountId: "r", date: date(2026, m, 4), amount: -299,
                                                       payee: "APPLE.COM/BILL", categoryId: "subscriptions", autoSort: "sure"))
            store.data.transactions.append(Transaction(id: "a1\(m)", accountId: "r", date: date(2026, m, 12), amount: -1_995,
                                                       payee: "APPLE.COM/BILL", categoryId: "subscriptions", autoSort: "sure"))
            // Tesla: Connectivity $9.99 on the 19th, plus charging that varies.
            store.data.transactions.append(Transaction(id: "tc\(m)", accountId: "r", date: date(2026, m, 19), amount: -999,
                                                       payee: "TESLA INC", categoryId: "gas", autoSort: "sure"))
            store.data.transactions.append(Transaction(id: "sc\(m)", accountId: "r", date: date(2026, m, 2 + m), amount: -(1_800 + m * 137),
                                                       payee: "TESLA INC", categoryId: "gas", autoSort: "sure"))
        }
        store.detectSubscriptions()
        XCTAssertEqual(store.data.transactions.first { $0.id == "tc9" }?.categoryId, "subscriptions", "Connectivity moves")
        XCTAssertEqual(store.data.transactions.first { $0.id == "sc9" }?.categoryId, "gas", "charging stays in Gas & Auto")
        let subs = store.recurringCharges().filter(\.isSubscription)
        XCTAssertEqual(subs.filter { $0.name == "APPLE.COM/BILL" }.count, 2, "iCloud and Apple One both found")
        XCTAssertTrue(subs.contains { $0.name == "TESLA INC" && $0.amount == 999 })
        XCTAssertEqual(BankSync.categorize(payee: "TESLA SUBSCRIPTION", amount: -999, rules: []), "subscriptions")
    }

    func testStoreNamesReadLikeApplesApps() {
        let cases = [
            ("SQ *BLUE BOTTLE #12", "Blue Bottle"),
            ("TST* HARBOR GRILL", "Harbor Grill"),
            ("PAYPAL *ETSY", "Etsy"),
            ("APPLE.COM/BILL 866-712-7753 CA", "Apple"),
            ("WALGREENS #1234", "Walgreens"),
            ("SHELL OIL 57444 NY", "Shell Oil"),
            ("MTA*NYCT PAYGO", "MTA"),
            ("TRADER JOE'S #552", "Trader Joe's"),
            ("THE HOME DEPOT", "The Home Depot"),
            ("AMC THEATRES", "AMC Theatres"),
            ("Online Transfer to SAV 1234", "Online Transfer to SAV 1234"),
        ]
        for (bank, shown) in cases { XCTAssertEqual(Merchant.clean(bank), shown, bank) }
        XCTAssertEqual(Money.signed(-725), "$7.25", "spending has no minus")
        XCTAssertEqual(Money.signed(2_000), "+$20.00", "money in has a plus")
    }

    func testExtraIncomeWaitsForAJobAndSavingIsOfferedFirst() {
        let store = makeStore()
        let month = store.currentMonth
        store.data.priorities = Priorities(savings: 100_000, cardPaydown: 0,
                                           plannedIncome: store.income(in: month) + 100_000)
        let before = store.monthPlan(month)
        store.data.transactions.append(Transaction(id: "bonus", accountId: "r", date: date(2026, 10, 14), amount: 300_000,
                                                   payee: "ACME BONUS", categoryId: "income"))
        let waiting = store.monthPlan(month)
        XCTAssertEqual(waiting.extraIncome, 200_000, "$3,000 in, $1,000 of it was expected")
        XCTAssertEqual(waiting.toSpend, before.toSpend, "not spending money until it has a job")
        XCTAssertTrue(store.attention().contains(.extraIncome(amount: 200_000)))

        store.useExtraIncome(200_000, as: .savings)
        let saved = store.monthPlan(month)
        XCTAssertEqual(saved.extraIncome, 0)
        XCTAssertEqual(saved.savings, before.savings + 200_000)
        XCTAssertEqual(saved.toSpend, before.toSpend, "saving it leaves spending money as it was")

        store.data.transactions.append(Transaction(id: "ot", accountId: "r", date: date(2026, 10, 14), amount: 50_000,
                                                   payee: "ACME BONUS", categoryId: "income"))
        store.useExtraIncome(50_000, as: .keep)
        XCTAssertEqual(store.monthPlan(month).toSpend, before.toSpend + 50_000)
    }

    func testPaydayReminderMovesThisPaychecksShareOnce() {
        let store = makeStore()
        store.data.priorities = Priorities(savings: 1_000_000, cardPaydown: 0, plannedIncome: 4_000_000)
        store.data.transactions.append(Transaction(id: "pay", accountId: "r", date: date(2026, 10, 14), amount: 2_000_000,
                                                   payee: "ACME PAYROLL", categoryId: "income"))
        // Half the month's income arrived: move half the month's savings.
        let reminder = store.paydayReminder()
        XCTAssertEqual(reminder?.title, "Payday: move $5,000 to savings")
        store.markAlertsSent(reminder?.keys ?? [])
        XCTAssertNil(store.paydayReminder(), "once per paycheck")
    }

    func testLimitsStepDownTowardTheGoalOnlyAfterAMonthWithinIt() {
        let store = makeStore()
        // Groceries usually $700; the goal is $300.
        store.stepDown("groceries", to: 30_000)
        XCTAssertEqual(store.category("groceries")!.limit, 63_000, "starts 10% under the usual")
        XCTAssertEqual(store.stepsToGoal(store.category("groceries")!), 7)

        // October stayed within $630 → November steps down 10%.
        store.now = { self.date(2026, 11, 15) }
        store.stepLimits()
        XCTAssertEqual(store.category("groceries")!.limit, 57_000)

        // November went over → December repeats the step.
        store.data.transactions.append(Transaction(id: "big", accountId: "r", date: date(2026, 11, 20), amount: -60_000,
                                                   payee: "Costco", categoryId: "groceries"))
        store.now = { self.date(2026, 12, 15) }
        store.stepLimits()
        XCTAssertEqual(store.category("groceries")!.limit, 57_000)
        XCTAssertEqual(store.category("groceries")!.goalLimit, 30_000)
    }

    func testLastMonthsPlanIsKeptWhenThisMonthsReplacesIt() {
        let store = makeStore()
        let october = store.currentMonth
        store.data.plan = SavingsPlan(month: october, goal: 20_000, limits: ["dining": 10_000])
        store.now = { self.date(2026, 11, 3) }
        store.useExtraIncome(1, as: .keep)  // makes November's plan
        XCTAssertEqual(store.monthPlan(october).savingsExtra, 20_000, "October's extra savings still counts for October")
        XCTAssertEqual(store.plannedLimit(store.category("dining")!, in: october), 10_000)
    }

    func testUsualPayIgnoresOvertimeAndTheSocialSecurityBump() {
        let store = makeStore()
        store.data.accounts.append(Account(id: "w", name: "Checking", institution: "Chase",
                                           kind: .checking, balance: 0, owner: .p2))
        // Weekly $1,700 since April; two overtime weeks, then September's
        // checks rise once Social Security stops being withheld.
        var day = date(2026, 4, 3), n = 0
        while day < store.currentMonth {
            let overtime = n == 5 || n == 12
            let afterCap = day >= date(2026, 9, 1)
            store.data.transactions.append(Transaction(id: "w\(n)", accountId: "w", date: day,
                                                       amount: overtime ? 230_000 : afterCap ? 182_000 : 170_000,
                                                       payee: "DISNEY PAYROLL", categoryId: "income"))
            day = store.calendar.date(byAdding: .day, value: 7, to: day)!
            n += 1
        }
        let source = store.incomeSources(before: store.currentMonth).first { $0.accountId == "w" }
        XCTAssertEqual(source?.monthly, 680_000, "4 typical $1,700 checks, not the $1,780+ average")
    }

    func testShortBankHistoryStillCountsPartnersPay() {
        let store = makeStore()
        // A bank that only shared from September 12: two paychecks, two weeks apart.
        store.data.accounts.append(Account(id: "b", name: "Adv Plus Banking", institution: "Bank of America",
                                           kind: .checking, balance: 0, owner: .p2))
        for (id, day) in [("j1", 12), ("j2", 26)] {
            store.data.transactions.append(Transaction(id: id, accountId: "b", date: date(2026, 9, day), amount: 250_000,
                                                       payee: "HOSPITAL PAYROLL", categoryId: "income"))
        }
        let source = store.incomeSources(before: store.currentMonth).first { $0.accountId == "b" }
        XCTAssertEqual(source?.monthly, 500_000, "two $2,500 paychecks two weeks apart: $5,000 a month")
        XCTAssertEqual(source?.estimated, true)
        XCTAssertEqual(source?.owner, .p2)
        XCTAssertNil(BudgetStore.projectedMonthly([store.data.transactions.first { $0.id == "j1" }!]), "one paycheck: can't tell")
    }

    func testBankThatStopsSendingIsFlagged() throws {
        let json = #"{"errors":["Connection to Bank of America may need attention"],"accounts":[{"id":"x","name":"Visa","balance":"-10.00","balance-date":1792800000,"org":{"name":"Bank of America"},"transactions":[]}]}"#
        let set = try JSONDecoder().decode(SimpleFIN.AccountSet.self, from: Data(json.utf8))
        XCTAssertEqual(set.errors?.first, "Connection to Bank of America may need attention")
        XCTAssertEqual(BankSync.bankDate(set.accounts[0]), Date(timeIntervalSince1970: 1_792_800_000))

        let store = makeStore()
        store.data.accounts[0].bankUpdated = date(2026, 10, 10)
        store.data.accounts[1].bankUpdated = date(2026, 10, 14)
        XCTAssertEqual(store.staleAccounts.map(\.id), ["r"], "5 days quiet is stale; 1 day isn't")
    }

    func testCoveringOverspendingMovesRoomForThisMonthOnly() {
        let store = makeStore()
        store.setLimit("shopping", 24_000)
        store.setLimit("dining", 50_000)
        store.data.transactions.append(Transaction(id: "s", accountId: "r", date: date(2026, 10, 9), amount: -26_000,
                                                   payee: "Target", categoryId: "shopping"))
        let month = store.currentMonth
        XCTAssertEqual(store.overruns(in: month).first { $0.id == "shopping" }?.over, 2_000)
        let source = store.coverSources(for: "shopping", in: month).first { $0.id == "dining" }
        XCTAssertEqual(source?.room, 50_000)

        store.cover("shopping", amount: 2_000, from: "dining", in: month)
        XCTAssertNil(store.overruns(in: month).first { $0.id == "shopping" }, "covered")
        XCTAssertEqual(store.limit(store.category("shopping")!, in: month), 26_000)
        XCTAssertEqual(store.limit(store.category("dining")!, in: month), 48_000)
        XCTAssertEqual(store.category("shopping")?.limit, 24_000, "the standing limit is unchanged")
        let next = store.month(1, from: month)
        XCTAssertEqual(store.limit(store.category("shopping")!, in: next), 24_000, "next month goes back")
    }

    func testRecommendationsCoverWhatsSpentAndMonthEndUsesTheOriginalPlan() {
        let store = makeStore()
        let shopping = store.category("shopping")!
        store.setLimit("groceries", 60_000)
        // Shopping usually $0, but $485 already went out this month.
        store.data.transactions.append(Transaction(id: "pc", accountId: "r", date: date(2026, 10, 9), amount: -48_500,
                                                   payee: "Ulta", categoryId: "shopping"))
        XCTAssertEqual(store.recommendedLimits(toSpend: 0)["shopping"], 49_000, "never below what's spent, even when cutting")
        XCTAssertEqual(store.standingInstead(of: 49_000, for: shopping), .some(nil), "next month goes back to no limit")

        // Re-balancing mid-month: shopping covers its $490 this month only;
        // groceries gets a new standing limit.
        store.savePlanLimits(["shopping": 490, "groceries": 800], loaded: ["groceries": 600], extra: 0,
                             in: store.currentMonth, thisMonthOnly: ["shopping": (490, nil)])
        XCTAssertNil(store.category("shopping")!.limit)
        XCTAssertEqual(store.limit(store.category("shopping")!, in: store.currentMonth), 49_000)
        XCTAssertEqual(store.category("groceries")!.limit, 80_000)
        // Month end judges against the plan the month started with.
        XCTAssertEqual(store.originalLimit(store.category("groceries")!, in: store.currentMonth), 60_000)
        XCTAssertNil(store.originalLimit(store.category("shopping")!, in: store.currentMonth))
        XCTAssertTrue(store.wasAdjusted(store.category("shopping")!, in: store.currentMonth))

        // Planning the month from its wrap-up makes the plan instead.
        store.savePlanLimits(["shopping": 490, "groceries": 900], loaded: ["shopping": 490, "groceries": 800], extra: 0,
                             in: store.currentMonth, planning: true)
        XCTAssertEqual(store.originalLimit(store.category("groceries")!, in: store.currentMonth), 90_000)
        XCTAssertFalse(store.wasAdjusted(store.category("groceries")!, in: store.currentMonth))
    }

    /// A whole month the way Ron budgets: set the limits on the 2nd,
    /// overspend, cover it for the month, and check what month end and
    /// next month see.
    func testAMonthOfPlanningOverspendingAndCovering() {
        let store = makeStore()
        store.now = { self.date(2026, 10, 2) }
        let october = store.currentMonth
        func spend(_ id: String, _ day: Int, _ amount: Cents, _ category: String) {
            store.data.transactions.append(Transaction(id: id, accountId: "r", date: date(2026, 10, day), amount: -amount,
                                                       payee: "STORE \(id)", categoryId: category))
        }
        func limit(_ id: String, _ month: Date) -> Cents? { store.limit(store.category(id)!, in: month) }

        // Oct 2: making the plan.
        store.now = { self.date(2026, 10, 2) }
        XCTAssertTrue(store.isPlanningWindow(october))
        store.savePlanLimits(["dining": 500, "shopping": 300, "entertainment": 100], loaded: [:], extra: 0, in: october)
        let toSpendPlanned = store.monthPlan(october).toSpend

        // Oct 20: dining $100 over, shopping has $250 left.
        store.now = { self.date(2026, 10, 20) }
        XCTAssertFalse(store.isPlanningWindow(october))
        spend("d1", 10, 60_000, "dining")
        spend("s1", 12, 5_000, "shopping")
        spend("e1", 14, 2_000, "entertainment")
        let shown = ["dining": 500, "shopping": 300, "entertainment": 100]
        let spent = ["dining": 60_000, "shopping": 5_000, "entertainment": 2_000]
        let cover = BudgetStore.coverOverspending(limits: shown.mapValues { $0 * 100 }, spent: spent, unused: 0)
        XCTAssertEqual(cover.moves, [.init(to: "dining", from: "shopping", amount: 10_000)], "from the most room")
        XCTAssertEqual(cover.limits["entertainment"], 10_000, "not involved, not moved")
        let covered = cover.limits.mapValues { $0 / 100 }
        let thisMonthOnly = covered.filter { shown[$0.key] != $0.value }
            .mapValues { (shown: $0, standing: Optional<Cents>.none) }
            .reduce(into: [String: (shown: Int, standing: Cents?)]()) { r, e in r[e.key] = (e.value.shown, store.category(e.key)!.limit) }
        store.savePlanLimits(covered, loaded: shown, extra: 0, in: october, thisMonthOnly: thisMonthOnly)

        // October now: dining covered, shopping lowered, for this month only.
        XCTAssertEqual(limit("dining", october), 60_000)
        XCTAssertEqual(limit("shopping", october), 20_000)
        XCTAssertEqual(store.category("dining")!.limit, 50_000, "your plan is unchanged")
        XCTAssertEqual(store.category("shopping")!.limit, 30_000)
        XCTAssertEqual(store.monthPlan(october).toSpend, toSpendPlanned, "covering never changes spending money")
        XCTAssertTrue(store.overruns(in: october).isEmpty)

        // Month end judges against the plan made on the 2nd.
        XCTAssertEqual(store.originalLimit(store.category("dining")!, in: october), 50_000)
        XCTAssertTrue(store.wasAdjusted(store.category("dining")!, in: october))
        // The recap says where it went wrong: dining, $100 past the plan.
        let off = store.offPlan(in: october)
        XCTAssertEqual(off.over.first?.category.id, "dining")
        XCTAssertEqual(off.over.first?.over, 10_000)
        XCTAssertEqual(off.over.first?.purchases, 1)
        XCTAssertTrue(off.under.contains { $0.category.id == "shopping" }, "shopping went well")

        // November starts from the plan again, and October still adds up.
        store.now = { self.date(2026, 11, 3) }
        let november = store.currentMonth
        store.useExtraIncome(1, as: .keep)  // anything that makes November's plan
        XCTAssertEqual(limit("dining", november), 50_000)
        XCTAssertEqual(limit("shopping", november), 30_000)
        XCTAssertEqual(limit("dining", october), 60_000, "October keeps its cover")
    }

    func testCoverOverspendingMovesOnlyWhatsNeededAndIsSafeToRepeat() {
        // Dining $100 over, Kids $50 over (no room anywhere but groceries).
        let limits: [String: Cents] = ["dining": 50_000, "kids": 10_000, "groceries": 60_000, "gas": 20_000]
        let spent: [String: Cents] = ["dining": 60_000, "kids": 15_000, "groceries": 40_000, "gas": 19_950]
        let first = BudgetStore.coverOverspending(limits: limits, spent: spent, unused: 3_000)
        XCTAssertEqual(first.moves, [
            .init(to: "dining", from: BudgetStore.unassigned, amount: 3_000),
            .init(to: "dining", from: "groceries", amount: 7_000),
            .init(to: "kids", from: "groceries", amount: 5_000),
        ])
        XCTAssertEqual(first.limits["dining"], 60_000)
        XCTAssertEqual(first.limits["kids"], 15_000)
        XCTAssertEqual(first.limits["groceries"], 48_000)
        XCTAssertEqual(first.limits["gas"], 20_000, "categories not involved don't move")
        XCTAssertEqual(first.uncovered, 0)

        // Pressing it again changes nothing.
        let again = BudgetStore.coverOverspending(limits: first.limits, spent: spent, unused: 0)
        XCTAssertEqual(again.limits, first.limits)
        XCTAssertTrue(again.moves.isEmpty)

        // No room anywhere: say how far past the plan, don't hide it.
        let stuck = BudgetStore.coverOverspending(limits: ["dining": 50_000], spent: ["dining": 60_000], unused: 0)
        XCTAssertEqual(stuck.uncovered, 10_000)
    }

    func testBudgetPageListsWhatNeedsYouAndMostUsedCategoriesFirst() {
        let store = makeStore()
        store.setLimit("shopping", 24_000)
        store.setLimit("dining", 50_000)
        store.setLimit("groceries", 100_000)
        store.data.transactions.append(Transaction(id: "s", accountId: "r", date: date(2026, 10, 9), amount: -26_040,
                                                   payee: "Target", categoryId: "shopping"))
        store.data.transactions.append(Transaction(id: "d", accountId: "r", date: date(2026, 10, 9), amount: -40_000,
                                                   payee: "Chipotle", categoryId: "dining"))
        let items = store.attention()
        XCTAssertTrue(items.contains(.over(categoryId: "shopping", amount: 2_040)))
        XCTAssertTrue(items.contains(.toCheck(count: 2)))
        XCTAssertFalse(items.contains(.bank))

        // Two or more over: one row to rebalance them together.
        store.data.transactions.append(Transaction(id: "d2", accountId: "r", date: date(2026, 10, 10), amount: -20_000,
                                                   payee: "Nobu", categoryId: "dining"))
        let together = store.attention()
        XCTAssertTrue(together.contains(.rebalance(categories: 2, amount: 2_040 + 10_000)))
        XCTAssertFalse(together.contains { if case .over = $0 { true } else { false } })

        // Dining 120%, shopping 108%, groceries 13%: closest to the limit first.
        let rows = store.categoryRows(in: store.currentMonth).map(\.id)
        XCTAssertEqual(Array(rows.prefix(3)), ["dining", "shopping", "groceries"])
        XCTAssertFalse(rows.contains("housing"), "bills aren't everyday rows")
    }

    func testTicketsAndFinesAreMinimized() {
        let store = makeStore()
        let id = store.addCategory("Parking Tickets", group: "Everyday")
        XCTAssertEqual(store.category(id)?.group, Category.avoidGroup, "fines start in Minimize")
        store.data.transactions.append(Transaction(id: "t", accountId: "r", date: date(2026, 10, 3), amount: -6_500,
                                                   payee: "NYC FINANCE PARKING", categoryId: id))
        XCTAssertEqual(store.minimizeSpent(in: store.currentMonth), 6_500)
        store.setGroup(id, "Everyday")
        XCTAssertEqual(store.minimizeSpent(in: store.currentMonth), 0, "you can move it back")
        XCTAssertFalse(BudgetStore.isFineName("Fitness"))
    }

    func testSavingThePlanKeepsCoversAndOnlyChangesEditedLimits() {
        let store = makeStore()
        store.setLimit("shopping", 24_000)
        store.setLimit("dining", 50_000)
        store.setLimit("groceries", 60_000)
        let month = store.currentMonth
        store.cover("shopping", amount: 2_000, from: "dining", in: month)

        // What Plan loads: this month's limits, covers included.
        let loaded = Dictionary(uniqueKeysWithValues: store.everydayCategories.map {
            ($0.id, (store.limit($0, in: month) ?? 0) / 100)
        })
        XCTAssertEqual(loaded["shopping"], 260, "Plan shows the covered limit")
        XCTAssertEqual(loaded["dining"], 480)

        // Saving untouched keeps the cover.
        store.savePlanLimits(loaded, loaded: loaded, extra: 0, in: month)
        XCTAssertEqual(store.limit(store.category("shopping")!, in: month), 26_000)
        XCTAssertEqual(store.category("shopping")?.limit, 24_000)

        // Editing groceries changes only groceries; editing dining replaces its cover.
        var edited = loaded
        edited["groceries"] = 550
        edited["dining"] = 450
        store.savePlanLimits(edited, loaded: loaded, extra: 0, in: month)
        XCTAssertEqual(store.category("groceries")?.limit, 55_000)
        XCTAssertEqual(store.category("dining")?.limit, 45_000)
        XCTAssertEqual(store.limit(store.category("dining")!, in: month), 45_000, "what you typed applies now")
        XCTAssertEqual(store.limit(store.category("shopping")!, in: month), 26_000, "shopping's cover stays")

        // An extra-savings month with no covers left still saves the extra.
        store.savePlanLimits(edited, loaded: edited, extra: 30_000, in: month)
        XCTAssertEqual(store.plan?.goal, 30_000)
    }

    func testTwoPhonesMergeWithoutLosingEitherPersonsChanges() {
        let base = makeStore().data
        // Ron sorts a purchase and changes the plan; Jadira sorts a different one and adds a trip.
        var ron = base
        var jadira = base
        let first = base.transactions[0].id, second = base.transactions[1].id
        ron.transactions[0].categoryId = "home"
        ron.priorities = Priorities(savings: 100_000)
        jadira.transactions[1].categoryId = "gifts"
        jadira.trips.append(Trip(id: "miami", name: "Miami", start: date(2026, 12, 1), end: date(2026, 12, 5), budget: 250_000))
        // A new bank purchase arrives on Ron's phone only.
        ron.transactions.append(Transaction(id: "new", accountId: "r", date: date(2026, 10, 14), amount: -1_200,
                                            payee: "Joe's Pizza", categoryId: "dining"))

        // Ron's phone merges Jadira's saved copy.
        let merged = BudgetMerge.merge(local: ron, remote: jadira, base: base)
        XCTAssertEqual(merged.transactions.first { $0.id == first }?.categoryId, "home", "Ron's sort kept")
        XCTAssertEqual(merged.transactions.first { $0.id == second }?.categoryId, "gifts", "Jadira's sort kept")
        XCTAssertEqual(merged.priorities?.savings, 100_000, "Ron's plan kept")
        XCTAssertTrue(merged.trips.contains { $0.id == "miami" }, "Jadira's trip kept")
        XCTAssertTrue(merged.transactions.contains { $0.id == "new" }, "new bank purchase kept")
        XCTAssertEqual(merged.transactions.count, base.transactions.count + 1)

        // A reinstall (empty phone, no last sync) takes iCloud's budget.
        let restored = BudgetMerge.merge(local: BudgetData(), remote: merged, base: nil)
        XCTAssertEqual(restored.priorities?.savings, 100_000)
        XCTAssertEqual(restored.trips.count, merged.trips.count)
        XCTAssertEqual(restored.transactions.count, merged.transactions.count)
    }

    func testOnePhonesRefreshDoesntWipeTheOthersBusinessOrIncome() {
        let base = makeStore().data
        let purchase = base.transactions.first { $0.amount < 0 }!.id
        let deposit = base.transactions.first { $0.amount > 0 }!.id
        var ron = base, jadira = base
        // Ron marks a purchase as business and a deposit as income.
        ron.transactions[ron.transactions.firstIndex { $0.id == purchase }!].business = true
        ron.transactions[ron.transactions.firstIndex { $0.id == deposit }!].categoryId = "income"
        // Jadira's phone syncs with the bank: the same two get refreshed.
        let jp = jadira.transactions.firstIndex { $0.id == purchase }!
        jadira.transactions[jp].isPending = !jadira.transactions[jp].isPending
        let jd = jadira.transactions.firstIndex { $0.id == deposit }!
        jadira.transactions[jd].bankCategory = "Deposit"

        // Either way round, both changes survive.
        for merged in [BudgetMerge.merge(local: jadira, remote: ron, base: base),
                       BudgetMerge.merge(local: ron, remote: jadira, base: base)] {
            let p = merged.transactions.first { $0.id == purchase }!
            let d = merged.transactions.first { $0.id == deposit }!
            XCTAssertEqual(p.business, true, "Ron's business mark kept")
            XCTAssertEqual(p.isPending, jadira.transactions[jp].isPending, "the bank refresh kept")
            XCTAssertEqual(d.categoryId, "income", "Ron's income kept")
            XCTAssertEqual(d.bankCategory, "Deposit")
        }

        // Accounts too: Jadira hides one while Ron's sync updates its balance.
        var ron2 = base, jadira2 = base
        ron2.accounts[0].balance += 1_000
        jadira2.accounts[0].hidden = true
        let merged = BudgetMerge.merge(local: ron2, remote: jadira2, base: base)
        XCTAssertEqual(merged.accounts[0].hidden, true)
        XCTAssertEqual(merged.accounts[0].balance, base.accounts[0].balance + 1_000)
    }

    func testRolloverCarriesUnspentIntoNextMonth() {
        let store = makeStore()
        store.setLimit("dining", 30_000)
        let october = store.currentMonth, november = store.month(1, from: october)
        store.setRollover("dining", true)  // from October on
        let spentOct = store.spent("dining", in: october)
        XCTAssertEqual(store.rolledIn(store.category("dining")!, to: november), max(0, 30_000 - spentOct))
        XCTAssertEqual(store.limit(store.category("dining")!, in: november), 30_000 + max(0, 30_000 - spentOct))
        XCTAssertEqual(store.plannedLimit(store.category("dining")!, in: november), 30_000, "plan edits the base")
        XCTAssertEqual(store.rolledIn(store.category("dining")!, to: october), 0, "nothing before it was turned on")
        store.setRollover("dining", false)
        XCTAssertEqual(store.limit(store.category("dining")!, in: november), 30_000)
    }

    func testLastMonthsLeftoverCanGoToSavingsOrCards() {
        let store = makeStore()
        store.now = { self.date(2026, 11, 3) }  // early November; October is finished
        guard let left = store.unspentLastMonth() else { return XCTFail("October left money unspent") }
        let before = store.monthPlan(store.currentMonth)
        store.useUnspent(left.amount, for: left.month, as: .cards)
        let after = store.monthPlan(store.currentMonth)
        XCTAssertEqual(after.cardPaydown, before.cardPaydown + left.amount)
        XCTAssertEqual(after.toSpend, before.toSpend, "last month's money, so this month's spending money stays")
        XCTAssertNil(store.unspentLastMonth(), "asked once")
        // Saving the Plan keeps it.
        store.savePlanLimits([:], loaded: [:], extra: 0, in: store.currentMonth)
        XCTAssertEqual(store.monthPlan(store.currentMonth).cardPaydown, after.cardPaydown)
    }

    func testAlertsForBillsLowBalanceAndLargePurchases() {
        let store = makeStore()  // today is Oct 15
        // A $90 phone bill on the 20th for three months; October's isn't paid yet.
        for m in 7...9 {
            store.data.transactions.append(Transaction(id: "v\(m)", accountId: "r", date: date(2026, m, 20), amount: -9_000,
                                                       payee: "VERIZON WIRELESS", categoryId: "phone"))
        }
        let reminder = store.billReminders().first { $0.title.contains("Verizon") }
        XCTAssertNotNil(reminder)
        XCTAssertEqual(store.calendar.component(.day, from: reminder!.fireDate), 18, "two days before the 20th")
        XCTAssertEqual(store.calendar.component(.hour, from: reminder!.fireDate), 9)

        // Checking below what's due → warned once.
        for i in store.data.accounts.indices where store.data.accounts[i].kind == .checking {
            store.data.accounts[i].balance = 1_000
        }
        let low = store.lowBalanceAlert(threshold: 50_000)
        XCTAssertNotNil(low)
        store.markAlertsSent([low!.key])
        XCTAssertNil(store.lowBalanceAlert(threshold: 50_000), "once a day")

        // A $640 purchase yesterday is large; a $40 one isn't.
        store.data.transactions.append(Transaction(id: "tv", accountId: "r", date: date(2026, 10, 14), amount: -64_000,
                                                   payee: "BEST BUY #123", categoryId: "shopping"))
        XCTAssertEqual(store.largePurchases(threshold: 30_000).map(\.id), ["tv"])
        store.markAlertsSent(["large-tv"])
        XCTAssertTrue(store.largePurchases(threshold: 30_000).isEmpty)
    }

    func testGoalsSetAsideAndTripsCanBeTurnedOff() {
        let store = makeStore()  // October
        let before = store.monthPlan(store.currentMonth).toSpend
        // $1,200 car insurance due in March: Oct–Mar is 6 months → $200 a month.
        store.saveGoal(Goal(id: "ins", name: "Car insurance", kind: .bill, target: 120_000,
                            due: date(2027, 3, 10), repeatsMonths: 12))
        XCTAssertEqual(store.goalMonthly(store.goals[0]), 20_000)
        // An emergency fund with $5,000 saved and $250 a month.
        store.saveGoal(Goal(id: "ef", name: "Emergency fund", kind: .emergency, target: 1_000_000,
                            saved: 500_000, monthly: 25_000))
        XCTAssertEqual(store.goalsSetAside(in: store.currentMonth), 45_000)
        XCTAssertEqual(store.monthPlan(store.currentMonth).toSpend, before - 45_000, "taken off the top")
        XCTAssertNotNil(store.monthsCovered(store.goals[1]))

        // Two months later, the hand-tracked emergency fund has both months added.
        store.now = { self.date(2026, 12, 2) }
        store.creditGoals()
        XCTAssertEqual(store.goals.first { $0.id == "ef" }?.saved, 550_000, "$5,000 + Oct and Nov at $250")
        store.creditGoals()
        XCTAssertEqual(store.goals.first { $0.id == "ef" }?.saved, 550_000, "only once per month")
        store.now = { self.date(2026, 10, 15) }

        store.goalUsed("ins")
        XCTAssertEqual(store.goals[0].saved, 0)
        XCTAssertEqual(store.calendar.component(.year, from: store.goals[0].due!), 2028, "next year's bill")

        store.data.tripFund = TripFund(monthly: 30_000, start: store.currentMonth, startingBalance: 0)
        XCTAssertEqual(store.tripSetAside(in: store.currentMonth), 30_000)
        store.data.tripsOff = true
        XCTAssertEqual(store.tripSetAside(in: store.currentMonth), 0, "trips turned off")
    }

    func testSplittingAPurchaseByCategoryAndPerson() {
        let store = makeStore()
        let month = store.currentMonth
        store.data.transactions.append(Transaction(id: "costco", accountId: "r", date: date(2026, 10, 12), amount: -20_000,
                                                   payee: "COSTCO WHSE #123", categoryId: "groceries"))
        let groceriesBefore = store.spent("groceries", in: month)
        let homeBefore = store.spent("home", in: month)
        let anaBefore = store.spentByOwner(in: month)[.p2] ?? 0

        // $150 groceries for Ron, $50 home for Jadira.
        store.split("costco", into: [Split(categoryId: "groceries", amount: -15_000, owner: .p1),
                                     Split(categoryId: "home", amount: -5_000, owner: .p2)])
        XCTAssertEqual(store.spent("groceries", in: month), groceriesBefore - 5_000)
        XCTAssertEqual(store.spent("home", in: month), homeBefore + 5_000)
        XCTAssertEqual(store.spentByOwner(in: month)[.p2] ?? 0, anaBefore + 5_000, "Jadira's part counts as hers")
        XCTAssertEqual(BudgetStore.baseId("costco#1"), "costco")

        store.split("costco", into: [])
        XCTAssertNil(store.data.transactions.first { $0.id == "costco" }?.splits, "back to one purchase")
        XCTAssertEqual(store.spent("groceries", in: month), groceriesBefore)
    }

    func testMarkingARobinhoodTransferAsInvestingCountsAsSavings() {
        let store = makeStore()
        let month = store.currentMonth
        store.data.transactions.append(Transaction(id: "rh", accountId: "r", date: date(2026, 10, 8), amount: -50_000,
                                                   payee: "ROBINHOOD FUNDS", categoryId: nil, isTransfer: true))
        let before = store.savedAndInvested(in: month)
        XCTAssertEqual(store.transferLabel(store.data.transactions.last!), "Credit card payment", "looks like a card payment at first")
        store.setSaving("rh", true)
        XCTAssertEqual(store.savedAndInvested(in: month), before + 50_000)
        XCTAssertEqual(store.transferLabel(store.data.transactions.last!), "Saved & invested")
        // The next one worded the same way counts on its own.
        store.data.transactions.append(Transaction(id: "rh2", accountId: "r", date: date(2026, 10, 12), amount: -20_000,
                                                   payee: "ROBINHOOD FUNDS", categoryId: nil, isTransfer: true))
        XCTAssertEqual(store.savedAndInvested(in: month), before + 70_000)
    }

    func testDepositsIntoAnInvestmentAccountCountEvenUnmatched() {
        let store = makeStore()
        let month = store.currentMonth
        store.data.accounts.append(Account(id: "rhi", name: "Robinhood Investing", institution: "Robinhood",
                                           kind: .investment, balance: 0, owner: .p1))
        let before = store.savedAndInvested(in: month)
        store.data.transactions.append(Transaction(id: "dep", accountId: "rhi", date: date(2026, 10, 9), amount: 50_000,
                                                   payee: "ACH Deposit", categoryId: nil))
        store.data.transactions.append(Transaction(id: "div", accountId: "rhi", date: date(2026, 10, 10), amount: 1_200,
                                                   payee: "Dividend from VTI", categoryId: nil))
        XCTAssertEqual(store.savedAndInvested(in: month), before + 50_000, "the deposit counts; the dividend is growth")
        // Buying a stock with it keeps the money invested; it doesn't take savings back.
        store.data.transactions.append(Transaction(id: "buy", accountId: "rhi", date: date(2026, 10, 10), amount: -50_000,
                                                   payee: "Buy Shares of Alphabet Class A", categoryId: nil, isTransfer: true))
        XCTAssertEqual(store.savedAndInvested(in: month), before + 50_000, "a stock purchase isn't a withdrawal")
        // Taking money out to the bank does count against it.
        store.data.transactions.append(Transaction(id: "wd", accountId: "rhi", date: date(2026, 10, 11), amount: -10_000,
                                                   payee: "Withdrawal to Chase", categoryId: nil, isTransfer: true))
        XCTAssertEqual(store.savedAndInvested(in: month), before + 40_000)

        // The Chase side, marked as investing, isn't counted a second time.
        store.data.transactions.append(Transaction(id: "out", accountId: "r", date: date(2026, 10, 9), amount: -50_000,
                                                   payee: "ROBINHOOD FUNDS", categoryId: nil, isTransfer: true))
        store.setSaving("out", true)
        XCTAssertEqual(store.savedAndInvested(in: month), before + 40_000, "counted once (after the $100 withdrawal)")
    }

    /// Last month's leftover is already saved (income − spent), so Wrap up
    /// doesn't ask; Needs attention offers to move it, and moving it adds
    /// it to this month's savings without changing spending money.
    func testLastMonthsLeftoverIsANudgeNotAWrapUpQuestion() {
        let store = BudgetStore(data: DemoData.make(), isDemo: true)
        let last = store.month(-1, from: store.currentMonth)
        XCTAssertEqual(store.monthCheckIn()?.unspent ?? 0, 0, "not a Wrap up step")
        XCTAssertEqual(store.saved(in: last), store.income(in: last) - store.totalSpent(in: last, includeTrips: true))
        guard let nudge = store.leftoverNudge() else { return XCTFail("the sample budget's last month is under") }
        XCTAssertTrue(store.attention().contains(.leftover(amount: nudge.toMove)))
        let before = store.monthPlan(store.currentMonth)
        store.moveLeftoverToSavings()
        let after = store.monthPlan(store.currentMonth)
        XCTAssertEqual(after.savings, before.savings + nudge.toMove)
        XCTAssertEqual(after.toSpend, before.toSpend + nudge.covering, "spending money doesn't change")
        XCTAssertNil(store.leftoverNudge(), "asked once")
        XCTAssertFalse(store.attention().contains { if case .leftover = $0 { return true }; return false })
    }

    /// October was under, November is already over: October's leftover is
    /// still in checking paying for November, so it isn't offered to savings.
    func testLastMonthsLeftoverCoversThisMonthsOverspendingFirst() {
        let store = BudgetStore(data: DemoData.make(), isDemo: true)
        guard let unspent = store.monthCheckIn(includingLeftover: true)?.unspent, unspent > 0 else {
            return XCTFail("the sample budget's last month is under its plan")
        }
        XCTAssertEqual(store.monthCheckIn(includingLeftover: true)?.overThisMonth, 0, "November isn't over yet")
        XCTAssertEqual(store.monthCheckIn(includingLeftover: true)?.unspentFree, unspent, "so all of it is free")

        // This month goes over by more than last month's leftover.
        let toSpend = store.monthPlan(store.currentMonth).leftToSpend
        store.data.transactions.append(Transaction(id: "big", accountId: "joint", date: store.now(),
                                                   amount: -(toSpend + unspent + 5_000), payee: "Furniture Store",
                                                   categoryId: "shopping"))
        guard let check = store.monthCheckIn(includingLeftover: true) else { return XCTFail("October still needs wrapping up") }
        XCTAssertGreaterThan(check.overThisMonth, check.unspent)
        XCTAssertEqual(check.unspentFree, 0, "nothing left to move to savings")
        // Counting it toward this month: this month is over by that much less.
        let overBefore = -store.monthPlan(store.currentMonth).leftToSpend
        let savingsBefore = store.monthPlan(store.currentMonth).savings
        let saved = store.data
        store.useLeftover(check, as: .keep)
        XCTAssertEqual(-store.monthPlan(store.currentMonth).leftToSpend, overBefore - check.unspent)
        XCTAssertEqual(store.monthPlan(store.currentMonth).savings, savingsBefore, "nothing moved to savings")
        XCTAssertNil(store.monthCheckIn(includingLeftover: true).flatMap { $0.unspent > 0 ? $0 : nil }, "asked once")
        store.data = saved

        // Over by less than the leftover: only the rest is free.
        store.data.transactions.removeAll { $0.id == "big" }
        store.data.transactions.append(Transaction(id: "small", accountId: "joint", date: store.now(),
                                                   amount: -(toSpend + 2_000), payee: "Furniture Store",
                                                   categoryId: "shopping"))
        let partly = store.monthCheckIn(includingLeftover: true)!
        XCTAssertEqual(partly.overThisMonth, 2_000)
        XCTAssertEqual(partly.unspentFree, unspent - 2_000 >= 1_000 ? (unspent - 2_000) / 100 * 100 : 0)
        // Savings gets only the free part; this month is no longer over.
        let savingsBefore2 = store.monthPlan(store.currentMonth).savings
        store.useLeftover(partly, as: .savings)
        XCTAssertEqual(store.monthPlan(store.currentMonth).savings, savingsBefore2 + (unspent - 2_000))
        XCTAssertEqual(store.monthPlan(store.currentMonth).leftToSpend, 0)
    }

    /// Overspending is paid back next month, so it can't pile up month after month.
    func testLastMonthsOverspendingIsPaidBackFromThisMonth() {
        let store = BudgetStore(data: DemoData.make(), isDemo: true)
        let last = store.month(-1, from: store.currentMonth)
        let left = store.monthPlan(last).leftToSpend
        store.data.transactions.append(Transaction(id: "over", accountId: "joint",
                                                   date: store.calendar.date(byAdding: .day, value: 14, to: last)!,
                                                   amount: -(left + 50_000), payee: "Furniture Store", categoryId: "shopping"))
        guard let check = store.monthCheckIn() else { return XCTFail("last month went over") }
        XCTAssertEqual(check.overspent, 50_000)
        XCTAssertEqual(check.unspent, 0)

        let before = store.monthPlan(store.currentMonth).toSpend
        store.payBackOverspending(check.overspent, for: check.month)
        XCTAssertEqual(store.monthPlan(store.currentMonth).toSpend, before - 50_000, "this month has that much less")
        XCTAssertEqual(store.monthPlan(store.currentMonth).paidBack, 50_000, "shown as Paying back")
        XCTAssertEqual(store.monthCheckIn()?.overspent ?? 0, 0, "asked once")
        XCTAssertEqual(store.monthPlan(last).leftToSpend, -50_000, "last month's own numbers don't change")
    }

    /// A big overspend is spread over a few months, each share under a fifth
    /// of a month's spending money, and the shares add up exactly.
    func testABigOverspendIsSpreadOverMonthsThatAddUp() {
        XCTAssertEqual(BudgetStore.paybackMonths(40_000, toSpend: 900_000), 1, "small: all at once")
        XCTAssertEqual(BudgetStore.paybackMonths(200_000, toSpend: 500_000), 2)
        XCTAssertEqual(BudgetStore.paybackMonths(5_000_000, toSpend: 500_000), 6, "never more than 6 months")
        let p = Payback(id: "2026-11", start: date(2026, 12, 1), total: 100_001, months: 3)
        XCTAssertEqual((0..<3).map(p.share), [33_333, 33_333, 33_335])
        XCTAssertEqual((0..<3).map(p.share).reduce(0, +), 100_001)
        XCTAssertEqual(p.share(3), 0)

        let store = BudgetStore(data: DemoData.make(), isDemo: true)
        let this = store.currentMonth
        let before = (0..<4).map { store.monthPlan(store.month($0, from: this)).toSpend }
        store.payBackOverspending(90_000, over: 3, for: store.month(-1, from: this))
        let after = (0..<4).map { store.monthPlan(store.month($0, from: this)).toSpend }
        XCTAssertEqual(zip(before, after).map { $0 - $1 }, [30_000, 30_000, 30_000, 0], "a third each, then done")
        XCTAssertEqual(store.paybacks(in: store.month(1, from: this)).first?.index, 1, "2 of 3")
        XCTAssertEqual(store.monthPlan(store.month(-1, from: this)).paidBack, 0, "the month that went over isn't touched")
    }

    /// Dining over its limit two months running: Wrap up asks about the cause,
    /// recommends bringing it back down when the budget is tight, and asks once.
    func testACategoryOverMonthAfterMonthIsAskedAboutAtWrapUp() {
        let store = makeStore()  // October
        store.setLimit("dining", 40_000)
        for m in [8, 9] {
            store.data.transactions.append(Transaction(id: "d\(m)", accountId: "r", date: date(2026, m, 15),
                                                       amount: -52_000, payee: "Olive Garden", categoryId: "dining"))
        }
        guard let o = store.repeatOverruns().first(where: { $0.category.id == "dining" }) else {
            return XCTFail("two months over")
        }
        XCTAssertEqual(o.months, 2)
        XCTAssertEqual(o.usualSpent, 52_000)
        XCTAssertEqual(o.limit, 40_000)
        XCTAssertEqual(o.perWeek, 40_000 * 7 / 30)
        XCTAssertTrue(store.monthCheckIn()?.repeats.contains(o) ?? false, "part of Wrap up")
        let check = store.monthCheckIn()!
        XCTAssertEqual(check.decisions, check.repeats.count
                       + [check.savingsShort, check.savingsUsed, check.cardsShort, check.unspent, check.overspent].filter { $0 > 0 }.count)
        XCTAssertEqual(store.monthStart()?.wrapUpLeft ?? check.decisions, check.decisions, "Start the month counts it too")

        // Bring it back down: the limit stays, and it isn't asked again this month.
        let saved = store.data
        store.answerRepeatOverrun(o, .cutBack)
        XCTAssertEqual(store.category("dining")?.limit, 40_000)
        XCTAssertTrue(store.repeatOverruns().isEmpty)

        // Raise it: the limit becomes what it really costs, from now on.
        store.data = saved
        store.answerRepeatOverrun(o, .raise)
        XCTAssertEqual(store.category("dining")?.limit, 52_000)

        // One month over isn't a pattern.
        store.data = saved
        store.data.transactions.removeAll { $0.id == "d8" }
        XCTAssertNil(store.repeatOverruns().first { $0.category.id == "dining" })
    }

    /// Where it goes: shares of take-home use the same income and spending
    /// as Trends, add up, and labelling a category a need or a want only
    /// moves it between the two.
    func testWhereItGoesSharesAddUpAndMatchTrends() {
        let store = BudgetStore(data: DemoData.make(), isDemo: true)
        let last = store.lastFinishedMonth
        let income = store.income(in: last)
        XCTAssertGreaterThan(income, 0)
        let amounts = store.categoryAmounts(in: last)
        XCTAssertEqual(amounts.values.reduce(0, +), store.totalSpent(in: last), "the same total Trends shows")
        for (id, amount) in amounts {
            let share = store.incomeShare(id, in: last)!.now
            XCTAssertEqual(share * Double(income), Double(amount), accuracy: 1, "\(id): share × income = its spending")
        }
        // Food: eating out and groceries make 100% of food.
        let food = store.foodSplit(in: last)
        XCTAssertEqual(food.eatingOut, amounts["dining"] ?? 0)
        XCTAssertEqual(food.groceries, amounts["groceries"] ?? 0)

        // Needs + wants = spending; moving Dining to needs only moves it.
        let before = store.takeHomeSplit(in: last)
        XCTAssertEqual(before.needs + before.wants, store.totalSpent(in: last))
        XCTAssertEqual(store.kind(of: store.category("dining")!), .want)
        XCTAssertEqual(store.kind(of: store.category("groceries")!), .need)
        store.setKind(.need, for: "dining")
        let after = store.takeHomeSplit(in: last)
        XCTAssertEqual(after.needs, before.needs + (amounts["dining"] ?? 0))
        XCTAssertEqual(after.needs + after.wants, before.needs + before.wants)
        XCTAssertEqual(after.saved, before.saved, "saved doesn't depend on labels")

        // Nothing in the budget reads it: to spend is unchanged.
        let plan = store.monthPlan(store.currentMonth)
        store.setKind(.want, for: "groceries")
        XCTAssertEqual(store.monthPlan(store.currentMonth), plan)
    }

    /// When limits don't fit, Plan names a bills category holding more than
    /// usual (here, rent that went up), and a pay-back can be spread out.
    func testPlanNamesWhyLimitsDontFit() {
        let store = makeStore()  // October
        for (m, amount) in [(7, 200_000), (8, 200_000), (9, 260_000)] {
            store.data.transactions.append(Transaction(id: "rent\(m)", accountId: "r", date: date(2026, m, 1),
                                                       amount: -amount, payee: "Parkview Apts", categoryId: "housing"))
        }
        let october = store.currentMonth
        guard let rent = store.billsAboveUsual(in: october).first else { return XCTFail("rent is above its usual") }
        XCTAssertEqual(rent.category.id, "housing")
        XCTAssertEqual(rent.expected, 260_000, "the latest rent")
        XCTAssertEqual(rent.usual, 220_000)
        // Its money is the same as the plan's bills (the list explains, it doesn't change anything).
        XCTAssertEqual(store.monthPlan(october).bills, store.billLines(october).reduce(0) { $0 + $1.expected })

        // A pay-back starting this month can be spread; to spend goes up by the difference.
        store.payBackOverspending(90_000, for: store.month(-1, from: october))
        let before = store.monthPlan(october).toSpend
        store.spreadPayback(BudgetStore.monthKey(store.month(-1, from: october)), over: 3)
        XCTAssertEqual(store.monthPlan(october).toSpend, before + 60_000, "a third this month instead of all")
        XCTAssertEqual(store.monthPlan(store.month(1, from: october)).paidBack, 30_000)
    }

    /// Fit my limits starts from your limits, not what you usually spend:
    /// limits that fit are left alone, and ones that don't are trimmed (the
    /// most flexible most) without going back up toward the usual.
    func testFittingStartsFromYourLimitsNotYourUsual() {
        let store = makeStore()  // October; groceries usually $600
        let mine: [String: Cents] = ["groceries": 40_000, "dining": 30_000, "shopping": 20_000]
        // Enough to spend: your limits stay exactly as they are (not raised to the usual).
        let roomy = store.recommendedLimits(toSpend: 500_000, from: mine)
        XCTAssertEqual(roomy["groceries"], 40_000, "not pulled back up to the $600 usual")
        XCTAssertEqual(roomy["dining"], 30_000)
        // Too little: trimmed below your own limits, dining more than groceries.
        let tight = store.recommendedLimits(toSpend: 70_000, from: mine)
        XCTAssertLessThan(tight["dining"]!, 30_000)
        XCTAssertLessThanOrEqual(tight["groceries"]!, 40_000)
        XCTAssertGreaterThan(30_000 - tight["dining"]!, 40_000 - tight["groceries"]!, "flexible first")
        XCTAssertLessThanOrEqual(tight.values.reduce(0, +), mine.values.reduce(0, +))
    }

    /// Stopping one of a store's subscriptions (iCloud) leaves its other
    /// one (Apple One) in the usual, on every screen.
    func testStoppingOneOfAStoresSubscriptionsKeepsTheOther() {
        let store = makeStore()  // October
        for m in [7, 8, 9] {
            store.data.transactions.append(Transaction(id: "ic\(m)", accountId: "r", date: date(2026, m, 3),
                                                       amount: -299, payee: "APPLE.COM/BILL", categoryId: "subscriptions"))
            store.data.transactions.append(Transaction(id: "a1\(m)", accountId: "r", date: date(2026, m, 18),
                                                       amount: -1_995, payee: "APPLE.COM/BILL", categoryId: "subscriptions"))
        }
        let october = store.currentMonth
        let usual = store.averageSpent("subscriptions", before: october) ?? 0
        XCTAssertEqual(usual, 2_294)
        let id = BudgetStore.payeeKey("APPLE.COM/BILL") + "|2"
        store.data.stoppedBills = [StoppedBill(id: id, name: "Apple", categoryId: "subscriptions", amount: 299, from: october)]
        XCTAssertEqual(store.averageSpent("subscriptions", before: october), 1_995, "only iCloud leaves")
        XCTAssertEqual(store.billLines(october).first { $0.category.id == "subscriptions" }?.usual, 1_995, "Bills agrees")
    }

    /// A mortgage whose bank wording changed ("SUMMIT HOME LOANS", then
    /// "SUMMIT HOME LOANS FUTURE AMOUNT TRAN") is one bill: the old wording
    /// counts in its usual, so nothing extra is held as if a second bill
    /// were coming.
    func testABillWhoseWordingChangedIsntHeldTwice() {
        let store = makeStore()  // October
        let wording = ["SUMMIT HOME LOANS", "SUMMIT HOME LOANS FUTURE AMOUNT TRAN", "SUMMIT HOME LOANS FUTURE AMOUNT TRAN"]
        for (i, m) in [7, 8, 9].enumerated() {
            store.data.transactions.append(Transaction(id: "mort\(m)", accountId: "r", date: date(2026, m, 5),
                                                       amount: -250_000, payee: wording[i], categoryId: "housing"))
        }
        let october = store.currentMonth
        guard let bill = store.recurringCharges().first(where: { $0.categoryId == "housing" }) else {
            return XCTFail("the mortgage is found")
        }
        XCTAssertEqual(store.billUsual(bill, before: october), 250_000, "every month counts, whatever the wording")
        let line = store.billLines(october).first { $0.category.id == "housing" }
        XCTAssertEqual(line?.expected, 250_000, "one mortgage held, not a third more")
        XCTAssertTrue(store.billsAboveUsual(in: october).isEmpty, "nothing to explain in Plan")
        XCTAssertEqual(store.billBreakdown("housing").items.first?.usual, 250_000, "the bill's page agrees")
    }

    /// But a different charge from the same company (a yearly premium next to
    /// a monthly policy) isn't folded into the bill: it's still held for.
    func testADifferentChargeFromTheSameCompanyIsStillHeld() {
        let store = makeStore()  // October
        for m in [7, 8, 9] {
            store.data.transactions.append(Transaction(id: "auto\(m)", accountId: "r", date: date(2026, m, 10),
                                                       amount: -15_000, payee: "PINECREST INSURANCE AUTO", categoryId: "insurance"))
        }
        store.data.transactions.append(Transaction(id: "home", accountId: "r", date: date(2026, 8, 20),
                                                   amount: -90_000, payee: "PINECREST INS HOMEOWNERS", categoryId: "insurance"))
        let october = store.currentMonth
        guard let bill = store.recurringCharges().first(where: { $0.categoryId == "insurance" }) else {
            return XCTFail("the monthly policy is found")
        }
        XCTAssertEqual(store.billUsual(bill, before: october), 15_000, "the premium isn't the policy")
        let line = store.billLines(october).first { $0.category.id == "insurance" }
        XCTAssertEqual(line?.expected, 15_000 + 30_000, "the policy, plus the premium's usual share")
    }

    // MARK: - Actions no test ran before (from the coverage report)

    /// Adding to a goal and deleting it: the money set aside follows.
    func testAddingToAGoalAndDeletingIt() {
        let store = makeStore()  // October
        store.saveGoal(Goal(id: "g", name: "Couch", kind: .purchase, target: 120_000, due: date(2027, 4, 1)))
        store.addToGoal("g", 10_000)
        XCTAssertEqual(store.goals.first?.saved, 10_000)
        XCTAssertGreaterThan(store.monthPlan(store.currentMonth).goals, 0, "set aside each month")
        store.deleteGoal("g")
        XCTAssertTrue(store.goals.isEmpty)
        XCTAssertEqual(store.monthPlan(store.currentMonth).goals, 0, "nothing set aside once it's gone")
    }

    /// Deleting a trip puts its purchases back in their categories.
    func testDeletingATripPutsItsPurchasesBack() {
        let store = makeStore()  // October
        let october = store.currentMonth
        store.saveTrip(Trip(id: "beach", name: "Beach", start: date(2026, 10, 2), end: date(2026, 10, 4), budget: nil))
        var t = Transaction(id: "hotel", accountId: "r", date: date(2026, 10, 3), amount: -30_000, payee: "SEASIDE INN", categoryId: "dining")
        t.tripId = "beach"
        store.data.transactions.append(t)
        let withTrip = store.spent("dining", in: october)
        store.deleteTrip("beach")
        XCTAssertTrue(store.data.trips.isEmpty)
        XCTAssertNil(store.data.transactions.first { $0.id == "hotel" }?.tripId)
        XCTAssertEqual(store.spent("dining", in: october), withTrip + 30_000, "back in Dining")
    }

    /// Still paying: an income source quiet for weeks keeps counting.
    func testStillPayingIsRememberedAndCanBeUndone() {
        let store = makeStore()
        store.setStillPaying("payroll", true)
        XCTAssertEqual(store.data.incomeStillPaying, ["payroll"])
        store.setStillPaying("payroll", false)
        XCTAssertNil(store.data.incomeStillPaying, "nothing left stored")
    }

    /// A stopped bill reads as stopped from its month, and not after Restart.
    func testIsStoppedFollowsStopAndRestart() {
        let store = makeStore()
        for m in [7, 8, 9] {
            store.data.transactions.append(Transaction(id: "gym\(m)", accountId: "r", date: date(2026, m, 6),
                                                       amount: -4_000, payee: "RIVERSIDE GYM", categoryId: "fitness"))
        }
        let bill = store.recurringCharges().first { $0.name.uppercased().contains("RIVERSIDE") }!
        store.stopBill(bill, lastPayment: nil)
        XCTAssertTrue(store.isStopped(bill.id, in: store.currentMonth))
        XCTAssertFalse(store.isStopped(bill.id, in: store.month(-1, from: store.currentMonth)), "earlier months still had it")
        store.restartBill(bill.id)
        XCTAssertFalse(store.isStopped(bill.id, in: store.currentMonth))
    }

    /// Renaming trims and ignores blanks; hiding leaves the budget but keeps history.
    func testRenamingAndHidingACategory() {
        let store = makeStore()
        store.renameCategory("dining", to: "  Restaurants  ")
        XCTAssertEqual(store.category("dining")?.name, "Restaurants")
        store.renameCategory("dining", to: "   ")
        XCTAssertEqual(store.category("dining")?.name, "Restaurants", "a blank name is ignored")
        store.hideCategory("dining")
        XCTAssertFalse(store.everydayCategories.contains { $0.id == "dining" }, "out of the budget")
        XCTAssertEqual(store.data.categories.first { $0.id == "dining" }?.isHidden, true, "history kept")
    }

    /// Sorting one purchase, and whose an account is.
    func testSettingACategoryAndAnAccountsOwner() {
        let store = makeStore()
        store.data.transactions.append(Transaction(id: "p1", accountId: "r", date: date(2026, 10, 2), amount: -2_500,
                                                   payee: "CORNER DELI", categoryId: "shopping"))
        store.setCategory("p1", "dining", remember: true)
        XCTAssertEqual(store.data.transactions.first { $0.id == "p1" }?.categoryId, "dining")
        store.setOwner("r", .shared)
        XCTAssertEqual(store.account("r")?.owner, .shared)
    }

    /// Cards grew in a month when charges beat payments; Wrap up reads it.
    func testCardsGrewIsChargesMinusPayments() {
        let store = makeStore()  // October
        store.data.accounts.append(Account(id: "card", name: "Rewards Card", institution: "Bank", kind: .credit, balance: -80_000))
        let september = store.month(-1, from: store.currentMonth)
        store.data.transactions.append(Transaction(id: "c1", accountId: "card", date: date(2026, 9, 5), amount: -50_000,
                                                   payee: "HOME GOODS", categoryId: "shopping"))
        store.data.transactions.append(Transaction(id: "c2", accountId: "card", date: date(2026, 9, 20), amount: 20_000,
                                                   payee: "PAYMENT THANK YOU", categoryId: nil, isTransfer: true))
        XCTAssertEqual(store.cardsGrew(in: september), 30_000)
        store.data.transactions.append(Transaction(id: "c3", accountId: "card", date: date(2026, 9, 28), amount: 40_000,
                                                   payee: "PAYMENT THANK YOU", categoryId: nil, isTransfer: true))
        XCTAssertEqual(store.cardsGrew(in: september), 0, "paid down: it didn't grow")
    }

    /// "Savings covered it" / "Skip it": Wrap up stops asking, nothing moves.
    func testLettingGoStopsAskingAndMovesNoMoney() {
        let store = BudgetStore(data: DemoData.make(), isDemo: true)
        let last = store.month(-1, from: store.currentMonth)
        let left = store.monthPlan(last).leftToSpend
        store.data.transactions.append(Transaction(id: "over", accountId: "joint",
                                                   date: store.calendar.date(byAdding: .day, value: 14, to: last)!,
                                                   amount: -(left + 40_000), payee: "FURNITURE STORE", categoryId: "shopping"))
        guard let check = store.monthCheckIn(), check.overspent > 0 else { return XCTFail("last month went over") }
        let plan = store.monthPlan(store.currentMonth)
        store.letGo(.overspent, for: check.month)
        XCTAssertEqual(store.monthCheckIn()?.overspent ?? 0, 0, "asked once")
        XCTAssertEqual(store.monthPlan(store.currentMonth), plan, "nothing moves")
    }

    // MARK: - Is this a bill?

    private func json(_ d: BudgetData) -> NSObject {
        let raw = try! JSONEncoder.upside.encode(d)
        return try! JSONSerialization.jsonObject(with: raw) as! NSObject
    }

    /// A utility filed under Home, a little different each month: Upside
    /// asks, and Yes makes it a bill in the category you pick.
    func testAVaryingMonthlyChargeOutsideBillsIsAskedAndYesMakesItABill() {
        let store = makeStore()  // October
        for (m, amount) in [(7, 6_200), (8, 13_900), (9, 9_100)] {
            store.data.transactions.append(Transaction(id: "en\(m)", accountId: "r", date: date(2026, m, 14),
                                                       amount: -amount, payee: "RIVERBEND ENERGY", categoryId: "home"))
        }
        let october = store.currentMonth
        XCTAssertFalse(store.recurringCharges().contains { $0.name == "RIVERBEND ENERGY" }, "too varied to call on its own")
        guard let q = store.billQuestions().first(where: { $0.name == "RIVERBEND ENERGY" }) else { return XCTFail("asked") }
        XCTAssertEqual(q.kind, .monthly)
        XCTAssertEqual(q.amount, 9_100)
        XCTAssertTrue(store.attention().contains(.billQuestion(id: q.id)), "in Needs attention")

        let before = json(store.data)
        store.undoable("bill") { store.answerBillQuestion(q, asBillIn: "utilities") }
        XCTAssertTrue(store.recurringCharges().contains { $0.name == "RIVERBEND ENERGY" && $0.categoryId == "utilities" }, "a bill now")
        XCTAssertGreaterThan(store.billLines(october).first { $0.category.id == "utilities" }?.expected ?? 0, 0, "held for")
        XCTAssertNil(store.billQuestions().first { $0.id == q.id }, "asked once")
        store.undoLast()
        XCTAssertEqual(json(store.data), before, "Undo puts everything back")
    }

    /// "Not a bill" only remembers the answer: no money moves, no purchase moves.
    func testNoToABillQuestionMovesNothing() {
        let store = makeStore()
        for (m, amount) in [(7, 6_200), (8, 13_900), (9, 9_100)] {
            store.data.transactions.append(Transaction(id: "en\(m)", accountId: "r", date: date(2026, m, 14),
                                                       amount: -amount, payee: "RIVERBEND ENERGY", categoryId: "home"))
        }
        let q = store.billQuestions().first { $0.name == "RIVERBEND ENERGY" }!
        let plan = store.monthPlan(store.currentMonth), transactions = store.data.transactions
        store.answerBillQuestion(q, asBillIn: nil)
        XCTAssertEqual(store.monthPlan(store.currentMonth), plan)
        XCTAssertEqual(store.data.transactions, transactions)
        XCTAssertNil(store.billQuestions().first { $0.id == q.id })
    }

    /// Rent by Zelle to a person, about monthly: asked too.
    func testMonthlyZelleToAPersonIsAsked() {
        let store = makeStore()
        for (m, amount) in [(7, 180_000), (8, 185_000), (9, 240_000)] {
            store.data.transactions.append(Transaction(id: "z\(m)", accountId: "r", date: date(2026, m, 1),
                                                       amount: -amount, payee: "Zelle payment to Jordan Lee", categoryId: "gifts"))
        }
        XCTAssertNotNil(store.billQuestions().first { $0.kind == .monthly && $0.amount == 185_000 })
    }

    /// Groceries, dining and the like aren't asked about, however regular.
    func testEverydayStoresAreNeverAsked() {
        let store = makeStore()
        for m in [7, 8, 9] {
            store.data.transactions.append(Transaction(id: "g\(m)", accountId: "r", date: date(2026, m, 3),
                                                       amount: -9_000 - m * 1_000, payee: "CORNER MARKET", categoryId: "groceries"))
        }
        XCTAssertNil(store.billQuestions().first { $0.name == "CORNER MARKET" })
        // Nor two similar trips that happen to be three months apart.
        for (m, d) in [(4, 12), (7, 12)] {
            store.data.transactions.append(Transaction(id: "bulk\(m)", accountId: "r", date: date(2026, m, d),
                                                       amount: -24_000, payee: "WAREHOUSE CLUB", categoryId: "groceries"))
        }
        XCTAssertNil(store.billQuestions().first { $0.name == "WAREHOUSE CLUB" }, "not 'every 3 months'")
    }

    /// Every 3 months at about the same amount: offered money set aside, as a
    /// bill goal due one interval after the last charge.
    func testAQuarterlyBillIsOfferedMoneySetAside() {
        let store = makeStore()  // October
        for (m, amount) in [(4, 30_000), (7, 31_000)] {
            store.data.transactions.append(Transaction(id: "w\(m)", accountId: "r", date: date(2026, m, 15),
                                                       amount: -amount, payee: "LAKESIDE WATER DISTRICT", categoryId: "utilities"))
        }
        guard let q = store.billQuestions().first(where: { $0.name == "LAKESIDE WATER DISTRICT" }) else { return XCTFail("asked") }
        XCTAssertEqual(q.kind, .every(months: 3))
        XCTAssertEqual(q.monthly, (31_000 + 2) / 3)
        let before = store.monthPlan(store.currentMonth).goals
        store.setAsideForBill(q)
        let goal = store.goals.first { $0.name == "Lakeside Water District" || $0.id == "bill-\(q.key)" }
        XCTAssertEqual(goal?.repeatsMonths, 3)
        XCTAssertEqual(goal?.target, q.amount)
        XCTAssertEqual(goal?.due, date(2026, 10, 15))
        XCTAssertGreaterThan(store.monthPlan(store.currentMonth).goals, before, "money set aside")
        XCTAssertNil(store.billQuestions().first { $0.id == q.id }, "asked once")
    }

    // MARK: - Ordering In

    /// Delivery apps sort to Ordering In; restaurants stay in Dining, and
    /// Uber rides stay in Commuting.
    func testDeliveryAppsSortToOrderingIn() {
        let sort = { (payee: String) in BankSync.categorize(payee: payee, amount: -2_500, rules: []) }
        XCTAssertEqual(sort("DOORDASH*CORNER THAI"), "delivery")
        XCTAssertEqual(sort("UBER *EATS PENDING"), "delivery")
        XCTAssertEqual(sort("Uber Eats"), "delivery")
        XCTAssertEqual(sort("GRUBHUB*NOODLEHOUSE"), "delivery")
        XCTAssertEqual(sort("SEAMLESS*PIZZA PLACE"), "delivery")
        XCTAssertEqual(sort("CHIPOTLE 1234"), "dining")
        XCTAssertEqual(sort("UBER *TRIP"), "commute")
        XCTAssertEqual(BudgetStore.flexibility["delivery"], 1, "as easy to cut as dining")
        XCTAssertTrue(BudgetStore.neverBills.contains("delivery"))
        XCTAssertNotNil(Category.defaults.first { $0.id == "delivery" && $0.group == "Everyday" })
    }

    /// Once: past delivery orders and their rules move out of Dining, and a
    /// Dining limit is split so the two add up to what Dining had.
    func testPastDeliveryOrdersMoveOutOfDiningAndTheLimitSplits() {
        var data = BudgetData()
        let today = date(2026, 10, 20)
        if let i = data.categories.firstIndex(where: { $0.id == "dining" }) { data.categories[i].limit = 40_000 }
        for (n, d) in [date(2026, 8, 3), date(2026, 9, 3), date(2026, 10, 3)].enumerated() {
            data.transactions.append(Transaction(id: "dd\(n)", accountId: "r", date: d, amount: -6_000,
                                                 payee: "DOORDASH*CORNER THAI", categoryId: "dining"))
            data.transactions.append(Transaction(id: "ch\(n)", accountId: "r", date: d, amount: -2_000,
                                                 payee: "CHIPOTLE 1234", categoryId: "dining"))
        }
        data.rules.append(PayeeRule(payeeKey: BudgetStore.payeeKey("DOORDASH*CORNER THAI"), categoryId: "dining"))
        let total = data.transactions.reduce(0) { $0 + $1.amount }

        BudgetStore.splitDeliveryFromDining(&data, today: today)
        XCTAssertEqual(data.transactions.filter { $0.payee.hasPrefix("DOORDASH") }.map(\.categoryId), ["delivery", "delivery", "delivery"])
        XCTAssertEqual(data.transactions.filter { $0.payee.hasPrefix("CHIPOTLE") }.map(\.categoryId), ["dining", "dining", "dining"])
        XCTAssertEqual(data.rules.first?.categoryId, "delivery", "new orders follow")
        XCTAssertEqual(data.transactions.reduce(0) { $0 + $1.amount }, total, "no money appears or disappears")
        let dining = data.categories.first { $0.id == "dining" }?.limit
        let delivery = data.categories.first { $0.id == "delivery" }?.limit
        XCTAssertEqual(delivery, 6_000, "delivery's usual month, rounded to $10")
        XCTAssertEqual((dining ?? 0) + (delivery ?? 0), 40_000, "together, what Dining had")

        // Running it again changes nothing.
        let once = data
        BudgetStore.splitDeliveryFromDining(&data, today: today)
        XCTAssertEqual(data.transactions, once.transactions)
        XCTAssertEqual(data.categories, once.categories)
    }

    /// The split reaches every kept Dining limit: this month's plan (a
    /// December-only Dining), last month's plan, and the original plans that
    /// recaps compare with. Each still adds up to what Dining had.
    func testTheDeliverySplitReachesThisMonthsPlanAndPastRecaps() {
        var data = BudgetData()
        let today = date(2026, 10, 20)
        for (n, d) in [date(2026, 8, 3), date(2026, 9, 3), date(2026, 10, 3)].enumerated() {
            data.transactions.append(Transaction(id: "ue\(n)", accountId: "r", date: d, amount: -6_000,
                                                 payee: "UBER EATS", categoryId: "dining"))
        }
        data.plan = SavingsPlan(month: date(2026, 10, 1), goal: 0, limits: ["dining": 50_000, "shopping": 20_000])
        data.previousPlan = SavingsPlan(month: date(2026, 9, 1), goal: 0, limits: ["dining": 45_000])
        data.originalLimits = ["2026-09": ["dining": 45_000, "groceries": 60_000], "2026-08": ["groceries": 60_000]]

        BudgetStore.splitDeliveryFromDining(&data, today: today)
        XCTAssertEqual(data.plan?.limits["delivery"], 6_000)
        XCTAssertEqual(data.plan?.limits["dining"], 44_000, "October's plan still adds up to $500")
        XCTAssertEqual(data.plan?.limits["shopping"], 20_000, "others untouched")
        XCTAssertEqual(data.previousPlan?.limits["dining"], 39_000)
        XCTAssertEqual(data.previousPlan?.limits["delivery"], 6_000)
        XCTAssertEqual(data.originalLimits?["2026-09"]?["dining"], 39_000, "September's recap compares like with like")
        XCTAssertEqual(data.originalLimits?["2026-09"]?["delivery"], 6_000)
        XCTAssertNil(data.originalLimits?["2026-08"]?["delivery"], "a month without a Dining limit gets none")

        let once = data
        BudgetStore.splitDeliveryFromDining(&data, today: today)
        XCTAssertEqual(data.plan, once.plan, "safe to run twice")
        XCTAssertEqual(data.originalLimits, once.originalLimits)
    }

    /// A phone that ran the first version (orders moved, standing limit
    /// split, plans not) gets the plans split when the new version runs.
    func testTheSplitFinishesOnAPhoneThatRanTheFirstVersion() {
        var data = BudgetData()
        let today = date(2026, 10, 20)
        for (n, d) in [date(2026, 8, 3), date(2026, 9, 3), date(2026, 10, 3)].enumerated() {
            data.transactions.append(Transaction(id: "ue\(n)", accountId: "r", date: d, amount: -6_000,
                                                 payee: "UBER EATS", categoryId: "delivery"))  // already moved
        }
        if let d = data.categories.firstIndex(where: { $0.id == "dining" }) { data.categories[d].limit = 34_000 }
        if let o = data.categories.firstIndex(where: { $0.id == "delivery" }) { data.categories[o].limit = 6_000 }
        data.plan = SavingsPlan(month: date(2026, 10, 1), goal: 0, limits: ["dining": 50_000])

        BudgetStore.splitDeliveryFromDining(&data, today: today)
        XCTAssertEqual(data.plan?.limits["dining"], 44_000)
        XCTAssertEqual(data.plan?.limits["delivery"], 6_000)
        XCTAssertEqual(data.categories.first { $0.id == "dining" }?.limit, 34_000, "the standing split isn't done twice")
        XCTAssertEqual(data.categories.first { $0.id == "delivery" }?.limit, 6_000)
    }

    /// Where it goes counts ordering in as food eaten out.
    func testOrderingInCountsAsFoodEatenOut() {
        let store = makeStore()  // October
        store.data.transactions.append(Transaction(id: "o1", accountId: "r", date: date(2026, 9, 10), amount: -4_000,
                                                   payee: "UBER EATS", categoryId: "delivery"))
        let last = store.lastFinishedMonth
        let food = store.foodSplit(in: last)
        XCTAssertEqual(food.eatingOut, (store.categoryAmounts(in: last)["dining"] ?? 0) + 4_000)
    }

    /// Savings that paid for overspending isn't "nearly done": the card
    /// measures against the plan, and Wrap up offers to make it up from the
    /// next month's spending money (that money was spent, not left in checking).
    func testSavingsUsedForOverspendingIsMadeUpFromNextMonth() {
        let store = makeStore()
        store.data.accounts.append(Account(id: "sav", name: "Savings", institution: "Bank", kind: .savings, balance: 0, owner: .shared))
        store.data.priorities = Priorities(savings: 102_000)   // $1,020 a month
        store.now = { self.date(2026, 11, 3) }                  // October is finished
        let october = store.month(-1, from: store.currentMonth)
        store.data.previousPlan = SavingsPlan(month: october, goal: 0, limits: [:],
                                              cuts: [OverrunCut(id: "c", source: .savings, amount: 76_000, categoryId: "dining")])
        store.data.transactions.append(Transaction(id: "s1", accountId: "sav", date: date(2026, 10, 15), amount: 25_100,
                                                   payee: "TRANSFER FROM CHECKING", categoryId: nil, isTransfer: true))
        XCTAssertEqual(store.monthPlan(october).savings, 26_000, "the target was lowered to $260")
        XCTAssertEqual(store.cut(.savings, in: october), 76_000)

        guard let check = store.monthCheckIn() else { return XCTFail("October has a decision") }
        XCTAssertEqual(check.savingsShort, 0, "$251 of $260: nothing left unmoved worth asking about")
        XCTAssertEqual(check.savingsUsed, 76_000, "the $760 overspending took")
        XCTAssertGreaterThanOrEqual(check.decisions, 1, "it counts as a decision")

        let before = store.monthPlan(store.currentMonth)
        store.catchUp(.savingsUsed, check.savingsUsed, for: check.month)
        let after = store.monthPlan(store.currentMonth)
        XCTAssertEqual(after.savings, before.savings + 76_000, "saved in November instead")
        XCTAssertEqual(after.toSpend, before.toSpend - 76_000, "out of November's spending money: it was spent")
        XCTAssertEqual(store.monthCheckIn()?.savingsUsed ?? 0, 0, "asked once")
    }

    /// A limit below what's already spent this month: the category stays
    /// over (it's honest), and the money already spent is still counted in
    /// what limits use, so it comes out of what's left, not out of nowhere.
    func testALimitBelowWhatsSpentStaysOverAndIsStillCounted() {
        let store = makeStore()  // October
        let october = store.currentMonth
        store.data.transactions.append(Transaction(id: "sh", accountId: "r", date: store.now(), amount: -51_900,
                                                   payee: "DEPARTMENT STORE", categoryId: "shopping"))
        let shopping = store.category("shopping")!
        let loaded = (store.plannedLimit(shopping, in: october) ?? 0) / 100
        store.savePlanLimits(["shopping": 200], loaded: ["shopping": loaded], extra: 0, in: october)
        XCTAssertEqual(store.category("shopping")?.limit, 20_000)
        XCTAssertEqual(store.overruns(in: october).first { $0.id == "shopping" }?.over, 31_900, "$319 over, on show")
        let limits = Dictionary(uniqueKeysWithValues: store.everydayCategories.compactMap { c in
            store.plannedLimit(c, in: october).map { (c.id, $0) }
        })
        XCTAssertEqual(store.committedSpending(in: october),
                       store.committedSpending(limits: limits.merging(["shopping": 51_900]) { $1 }, in: october),
                       "counted at what's spent, not the $200 limit")
    }

    /// Everything that paid for overspending (savings, goals, trips, cards)
    /// is one Wrap up decision; making it up puts each back this month, out
    /// of this month's spending money, and it's asked once.
    func testEverythingThatCoveredOverspendingIsMadeUpInOneStep() {
        let store = makeStore()
        store.data.priorities = Priorities(savings: 100_000, cardPaydown: 20_000)
        store.now = { self.date(2026, 11, 3) }
        let october = store.month(-1, from: store.currentMonth)
        store.data.previousPlan = SavingsPlan(month: october, goal: 0, limits: [:], cuts: [
            OverrunCut(id: "s", source: .savings, amount: 70_000, categoryId: "shopping"),
            OverrunCut(id: "g", source: .goals, amount: 50_000, categoryId: "shopping"),
            OverrunCut(id: "t", source: .trips, amount: 20_000, categoryId: "dining"),
        ])
        guard let check = store.monthCheckIn() else { return XCTFail("October has a decision") }
        XCTAssertEqual(check.used[.savings], 70_000)
        XCTAssertEqual(check.used[.goals], 50_000)
        XCTAssertEqual(check.used[.trips], 20_000)
        XCTAssertNil(check.used[.cards], "cards weren't used")
        XCTAssertEqual(check.usedTotal, 140_000)

        let before = store.monthPlan(store.currentMonth)
        let saved = store.data
        store.makeUpUsed(check)
        let after = store.monthPlan(store.currentMonth)
        XCTAssertEqual(after.savings, before.savings + 70_000)
        XCTAssertEqual(after.goals, before.goals + 50_000)
        XCTAssertEqual(after.trips, before.trips + 20_000)
        XCTAssertEqual(after.toSpend, before.toSpend - 140_000, "all of it from November's spending money")
        XCTAssertTrue(store.monthCheckIn()?.used.isEmpty ?? true, "asked once")

        // Let it go: nothing changes, and it isn't asked again.
        store.data = saved
        store.letGo(.used, for: check.month)
        XCTAssertEqual(store.monthPlan(store.currentMonth), before)
        XCTAssertTrue(store.monthCheckIn()?.used.isEmpty ?? true)
    }

    /// Savings planned but not moved isn't a Wrap up question (it's still
    /// saved if it wasn't spent); the nudge offers to move it this month.
    func testUnmovedSavingsIsANudgeNotAWrapUpQuestion() {
        let store = makeStore()
        store.data.priorities = Priorities(savings: 50_000)  // $500 a month
        store.now = { self.date(2026, 11, 3) }  // October is finished, nothing was moved
        XCTAssertEqual(store.monthCheckIn()?.savingsShort ?? 0, 0, "not a Wrap up step")
        guard let nudge = store.leftoverNudge() else { return XCTFail("October's savings weren't moved") }
        XCTAssertGreaterThanOrEqual(nudge.toMove, 50_000)
        let before = store.monthPlan(store.currentMonth)
        store.moveLeftoverToSavings()
        let after = store.monthPlan(store.currentMonth)
        XCTAssertEqual(after.savings, before.savings + nudge.toMove, "this month's target includes it")
        XCTAssertEqual(after.toSpend, before.toSpend + nudge.covering, "it's last month's money, so spending money stays")
        XCTAssertNil(store.leftoverNudge(), "asked once")

        // Leaving it in checking: nothing changes, not asked again.
        let other = makeStore()
        other.data.priorities = Priorities(savings: 50_000)
        other.now = { self.date(2026, 11, 3) }
        let plan = other.monthPlan(other.currentMonth)
        let covering = other.leftoverNudge()?.covering ?? 0
        other.leaveLeftoverInChecking()
        XCTAssertEqual(other.monthPlan(other.currentMonth).savings, plan.savings)
        XCTAssertEqual(other.monthPlan(other.currentMonth).toSpend, plan.toSpend + covering)
        XCTAssertNil(other.leftoverNudge())
    }

    func testTripFundInARealAccountUsesItsBalanceAndIsntSavings() {
        let store = makeStore()
        store.data.accounts.append(Account(id: "trip", name: "Trips", institution: "Bank of America",
                                           kind: .savings, balance: 240_000, owner: .shared))
        store.data.transactions.append(Transaction(id: "tin", accountId: "trip", date: date(2026, 10, 5), amount: 150_000,
                                                   payee: "Transfer from checking", categoryId: nil, isTransfer: true))
        let withTrip = store.savedAndInvested(in: store.currentMonth)
        store.data.tripFund = TripFund(monthly: 150_000, start: store.currentMonth, accountId: "trip")
        XCTAssertEqual(store.tripFundBalance(), 240_000, "the account's balance")
        XCTAssertEqual(store.savedAndInvested(in: store.currentMonth), withTrip - 150_000, "trip money isn't savings")
    }

    func testABillWithItsOwnGoalIsntCountedTwice() {
        let store = makeStore()  // October
        // Car insurance: $1,200 twice a year, so its usual is $400 a month.
        for m in [4, 7] {
            store.data.transactions.append(Transaction(id: "ins\(m)", accountId: "r", date: date(2026, m, 10), amount: -120_000,
                                                       payee: "GEICO", categoryId: "insurance"))
        }
        let before = store.monthPlan(store.currentMonth)
        store.saveGoal(Goal(id: "g", name: "Car insurance", kind: .bill, target: 120_000,
                            due: date(2027, 1, 10), repeatsMonths: 6, categoryId: "insurance"))
        let after = store.monthPlan(store.currentMonth)
        // The plan holds back the goal's $300 (Oct–Jan), not also the usual each month.
        let usualInsurance = store.averageSpent("insurance", before: store.currentMonth) ?? 0
        XCTAssertEqual(after.bills, before.bills - usualInsurance)
        XCTAssertEqual(after.goals, 30_000)

        // The month it's paid, the payment comes from the fund, not this month's money.
        store.data.transactions.append(Transaction(id: "ins10", accountId: "r", date: date(2026, 10, 10), amount: -120_000,
                                                   payee: "GEICO", categoryId: "insurance"))
        let paid = store.monthPlan(store.currentMonth)
        XCTAssertEqual(paid.fundedByGoals, 120_000)
        XCTAssertEqual(paid.toSpend, after.toSpend, "paid from the fund")
    }

    func testMoneyInAGoalsAccountIsntAlsoSavings() {
        let store = makeStore()
        store.data.accounts.append(Account(id: "ef", name: "Emergency", institution: "Ally Bank", kind: .savings,
                                           balance: 500_000, owner: .shared))
        store.data.transactions.append(Transaction(id: "efin", accountId: "ef", date: date(2026, 10, 3), amount: 25_000,
                                                   payee: "Transfer from checking", categoryId: nil, isTransfer: true))
        let counted = store.savedAndInvested(in: store.currentMonth)
        store.saveGoal(Goal(id: "e", name: "Emergency fund", kind: .emergency, target: 1_000_000, accountId: "ef", monthly: 25_000))
        XCTAssertEqual(store.savedAndInvested(in: store.currentMonth), counted - 25_000, "it's the goal's money")
        XCTAssertEqual(store.goalSaved(store.goals[0]), 500_000)
    }

    func testIncomePotAddsEachPersonAndDropsStoppedPay() {
        let store = makeStore()
        store.data.transactions.removeAll { $0.categoryId == "income" }
        // Ron: $2,000 every two weeks. Ana: $1,500 on the 1st and 15th. Both into the same account.
        var day = date(2026, 7, 3), n = 0
        while day < date(2026, 10, 1) {
            n += 1
            store.data.transactions.append(Transaction(id: "r\(n)", accountId: "r", date: day, amount: 200_000,
                                                       payee: "ACME PAYROLL", categoryId: "income"))
            day = day.addingTimeInterval(14 * 86_400)
        }
        for m in 7...9 { for d in [1, 15] {
            store.data.transactions.append(Transaction(id: "a\(m)-\(d)", accountId: "r", date: date(2026, m, d),
                                                       amount: 150_000, payee: "CITY HOSPITAL DIR DEP", categoryId: "income"))
        } }
        // A side job that paid monthly and stopped in July.
        for m in 5...7 {
            store.data.transactions.append(Transaction(id: "x\(m)", accountId: "r", date: date(2026, m, 20),
                                                       amount: 50_000, payee: "GIG CO", categoryId: "income"))
        }
        let sources = store.incomeSources(before: store.currentMonth)
        XCTAssertEqual(sources.first { $0.name == "ACME PAYROLL" }?.monthly, 400_000)
        XCTAssertEqual(sources.first { $0.name == "CITY HOSPITAL DIR DEP" }?.monthly, 300_000)
        XCTAssertEqual(sources.first { $0.name == "GIG CO" }?.stopped, true, "no pay in over 5 weeks")
        XCTAssertEqual(store.averageIncome(before: store.currentMonth), 700_000, "both paychecks; the stopped one adds nothing")

        let acme = sources.first { $0.name == "ACME PAYROLL" }!.id
        let hospital = sources.first { $0.name == "CITY HOSPITAL DIR DEP" }!.id
        store.setIncomeOwner(acme, .p1)
        store.setIncomeOwner(hospital, .p2)
        let byOwner = store.usualIncomeByOwner(before: store.currentMonth)
        XCTAssertEqual(byOwner[.p1], 400_000)
        XCTAssertEqual(byOwner[.p2], 300_000)
    }
}

final class TransferTests: XCTestCase {
    func testAPaycheckIsNeverATransferAndOneMarkedByMistakeComesBack() {
        var data = BudgetData()
        data.accounts = [
            Account(id: "c", name: "Checking", institution: "Chase", kind: .checking, balance: 0),
            Account(id: "s", name: "Savings", institution: "Ally", kind: .savings, balance: 0),
        ]
        let day: TimeInterval = 86_400
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        func t(_ id: String, _ acct: String, _ d: Double, _ amount: Cents, _ payee: String, _ cat: String?,
               auto: String? = nil, transfer: Bool = false) -> Transaction {
            Transaction(id: id, accountId: acct, date: start.addingTimeInterval(d * day), amount: amount,
                        payee: payee, categoryId: cat, isTransfer: transfer, autoSort: auto)
        }
        data.transactions = [
            t("p1", "c", 0, 300_000, "ACME CORP DES:PPD", "income", auto: "hunch"),
            t("p2", "c", 14, 300_000, "ACME CORP DES:PPD", "income", auto: "hunch"),
            // The whole check moved out the same day: still a paycheck.
            t("p3", "c", 28, 300_000, "ACME CORP DES:PPD", "income", auto: "hunch"),
            t("o3", "s", 28, -300_000, "INTERNAL MOVE", nil),
            // Marked a transfer by an older version: back to income.
            t("p4", "c", 42, 300_000, "ACME CORP DES:PPD", nil, transfer: true),
        ]
        BankSync.markTransfers(&data)
        let byId = Dictionary(uniqueKeysWithValues: data.transactions.map { ($0.id, $0) })
        XCTAssertFalse(byId["p3"]!.isTransfer)
        XCTAssertEqual(byId["p3"]!.categoryId, "income")
        XCTAssertFalse(byId["p4"]!.isTransfer)
        XCTAssertEqual(byId["p4"]!.categoryId, "income")
    }

    func testIncomeScreenFindsADepositNotCountedAndCountsIt() {
        var data = BudgetData()
        data.accounts = [Account(id: "c", name: "Checking", institution: "Chase", kind: .checking, balance: 0)]
        let s = BudgetStore(data: data, isDemo: true)
        let today = Date()
        s.now = { today }
        s.data.transactions = [
            Transaction(id: "pay", accountId: "c", date: today.addingTimeInterval(-3 * 86_400), amount: 250_000,
                        payee: "DISNEY PAYROLL", categoryId: nil, isTransfer: true),
            Transaction(id: "small", accountId: "c", date: today.addingTimeInterval(-2 * 86_400), amount: 2_000,
                        payee: "Refund", categoryId: nil, isTransfer: true),
        ]
        XCTAssertEqual(s.uncountedDeposits().map(\.id), ["pay"], "$100 or more only")
        XCTAssertEqual(s.whyNotIncome(s.uncountedDeposits()[0]), "Counted as a transfer")
        s.countAsIncome("pay")
        XCTAssertTrue(s.uncountedDeposits().isEmpty)
        XCTAssertEqual(s.incomeTransactions.map(\.id), ["pay"])
        XCTAssertEqual(s.lastPaid(s.payerKey(s.incomeTransactions[0]))?.id, "pay")
    }

    func testADepositYouMarkedNotSpendingStaysThatWay() {
        var data = BudgetData()
        data.accounts = [Account(id: "c", name: "Checking", institution: "Chase", kind: .checking, balance: 0)]
        let start = Date(timeIntervalSince1970: 1_790_000_000)
        data.transactions = (0..<3).map { n in
            Transaction(id: "p\(n)", accountId: "c", date: start.addingTimeInterval(Double(n) * 14 * 86_400),
                        amount: 300_000, payee: "ACME CORP DES:PPD", categoryId: "income")
        }
        let s = BudgetStore(data: data, isDemo: true)
        // A one-off from the same payer you say isn't income (an expense payback).
        s.setTransfer("p2", true)
        XCTAssertEqual(s.data.userTransfers, ["p2"])
        BankSync.markTransfers(&s.data)
        XCTAssertTrue(s.data.transactions.first { $0.id == "p2" }!.isTransfer, "your choice wins over the paycheck check")
        s.setTransfer("p2", false)
        XCTAssertNil(s.data.userTransfers)
    }

    func testDepositsNotCountedLeaveOutYourOwnMovesButNotAMissingPaycheck() {
        var data = BudgetData()
        data.people = People(p1: "Ron", p2: "Jadira")
        data.accounts = [
            Account(id: "c", name: "Checking", institution: "Chase", kind: .checking, balance: 0),
            Account(id: "s", name: "Savings", institution: "Ally", kind: .savings, balance: 0),
            Account(id: "k", name: "Card", institution: "Amex", kind: .credit, balance: 0),
        ]
        let s = BudgetStore(data: data, isDemo: true)
        let today = Date()
        s.now = { today }
        func ago(_ d: Double) -> Date { today.addingTimeInterval(-d * 86_400) }
        s.data.transactions = [
            // Disney paid as income before; this one was taken for a transfer.
            Transaction(id: "d1", accountId: "c", date: ago(40), amount: 250_000, payee: "DISNEY PAYROLL", categoryId: "income"),
            Transaction(id: "d2", accountId: "c", date: ago(12), amount: 250_000, payee: "DISNEY PAYROLL", categoryId: nil, isTransfer: true),
            Transaction(id: "d2out", accountId: "s", date: ago(11), amount: -250_000, payee: "INTERNAL", categoryId: nil, isTransfer: true),
            // Savings → checking, by wording and by the matching amount.
            Transaction(id: "mv", accountId: "c", date: ago(5), amount: 50_000, payee: "ONLINE TRANSFER FROM SAV 1234", categoryId: nil, isTransfer: true),
            Transaction(id: "mvout", accountId: "s", date: ago(5), amount: -50_000, payee: "ONLINE TRANSFER TO CHK", categoryId: nil, isTransfer: true),
            // Money from Jadira.
            Transaction(id: "z", accountId: "c", date: ago(3), amount: 40_000, payee: "Zelle payment from JADIRA TEJADA", categoryId: nil, isTransfer: true),
            // A card refund isn't a deposit.
            Transaction(id: "ref", accountId: "k", date: ago(2), amount: 20_000, payee: "Amazon refund", categoryId: "shopping"),
            // A tax refund sorted as something else: shown.
            Transaction(id: "tax", accountId: "c", date: ago(1), amount: 90_000, payee: "IRS TREAS 310", categoryId: "shopping"),
        ]
        XCTAssertEqual(s.uncountedDeposits().map(\.id), ["tax", "d2"])
        XCTAssertEqual(s.whyNotIncome(s.data.transactions.first { $0.id == "tax" }!), "Sorted as Shopping")
        s.countAsIncome("d2")
        XCTAssertEqual(s.uncountedDeposits().map(\.id), ["tax"])
        XCTAssertEqual(Set(s.incomeTransactions.map(\.id)), ["d1", "d2"])
    }

    func testAPendingChargeGoesOnceItsFinalChargeArrivesHoweverOld() {
        var data = BudgetData()
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        func ago(_ d: Double) -> Date { now.addingTimeInterval(-d * 86_400) }
        var posted = Transaction(id: "c:posted", accountId: "c", date: ago(19), amount: -13_891,
                                 payee: "UBER *TRIP HELP.UBER.COM", categoryId: "commute")
        posted.business = true
        data.transactions = [
            // Named pending by the bank, not flagged; $132.97 before the tip.
            Transaction(id: "c:pend", accountId: "c", date: ago(20), amount: -13_297,
                        payee: "UBER PENDING TRANSACTION", categoryId: "commute"),
            posted,
            // A recent pending ride with no final charge yet: stays.
            Transaction(id: "c:recent", accountId: "c", date: ago(1), amount: -2_109,
                        payee: "UBER", categoryId: "commute", isPending: true),
            // An old pending charge the bank never finished: gone.
            Transaction(id: "c:stale", accountId: "c", date: ago(30), amount: -4_500,
                        payee: "HOTEL HOLD", categoryId: "travel", isPending: true),
            // Not pending, just a name.
            Transaction(id: "c:cafe", accountId: "c", date: ago(40), amount: -1_200,
                        payee: "PENDINGTON CAFE", categoryId: "dining"),
        ]
        XCTAssertTrue(BankSync.looksPending("UBER PENDING TRANSACTION"))
        XCTAssertFalse(BankSync.looksPending("PENDINGTON CAFE"))
        BankSync.dropReplacedPending(&data, now: now)
        XCTAssertEqual(Set(data.transactions.map(\.id)), ["c:posted", "c:recent", "c:cafe"])
    }

    func testAFriendSortedAsIncomeByMistakeCanBeTakenOut() {
        var data = BudgetData()
        data.accounts = [Account(id: "c", name: "Checking", institution: "Chase", kind: .checking, balance: 0)]
        let s = BudgetStore(data: data, isDemo: true)
        let today = Date()
        s.now = { today }
        s.data.transactions = [
            Transaction(id: "z1", accountId: "c", date: today.addingTimeInterval(-30 * 86_400), amount: 25_500,
                        payee: "Zelle payment from MATTHEW SPRING", categoryId: nil),
            Transaction(id: "pay", accountId: "c", date: today.addingTimeInterval(-3 * 86_400), amount: 300_000,
                        payee: "ACME PAYROLL", categoryId: "income"),
        ]
        s.categorize("z1", as: "income")          // the mistake, remembered as a rule
        XCTAssertEqual(Set(s.incomeTransactions.map(\.id)), ["z1", "pay"])
        let matthew = s.payerKey(s.data.transactions.first { $0.id == "z1" }!)
        s.removeIncomeSource(matthew)
        XCTAssertEqual(s.incomeTransactions.map(\.id), ["pay"], "only the paycheck is income")
        XCTAssertTrue(s.toCheck.contains { $0.id == "z1" }, "waits to be sorted")
        XCTAssertFalse(s.data.rules.contains { $0.categoryId == "income" && $0.payeeKey.contains("matthew") },
                       "the next Zelle from him isn't income either")
    }

    func testAPendingItemTheBankReplacedIsDropped() {
        var data = BudgetData()
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let window = DateInterval(start: now.addingTimeInterval(-14 * 86_400), end: now)
        data.transactions = [
            Transaction(id: "c:pend", accountId: "c", date: now.addingTimeInterval(-3 * 86_400), amount: 300_000,
                        payee: "ACME", categoryId: "income", isPending: true),
            Transaction(id: "c:old", accountId: "c", date: now.addingTimeInterval(-30 * 86_400), amount: -500,
                        payee: "Old", categoryId: nil, isPending: true),
            Transaction(id: "c:kept", accountId: "c", date: now.addingTimeInterval(-2 * 86_400), amount: -900,
                        payee: "Still pending", categoryId: nil, isPending: true),
        ]
        BankSync.dropVanishedPending(&data, accountId: "c", returned: ["c:kept", "c:posted"], window: window)
        XCTAssertEqual(Set(data.transactions.map(\.id)), ["c:old", "c:kept"],
                       "the replaced one goes; one outside the range asked about stays")
    }

    func testCardPaymentWordingFromBanks() {
        for payee in ["Payment to Chase card ending in 1234 11/01", "CHASE CREDIT CRD AUTOPAY", "CHASE CREDIT CRD EPAY",
                      "Online Banking payment to CRD 1234", "BA ELECTRONIC PAYMENT", "ONLINE PAYMENT, THANK YOU",
                      "AUTOMATIC PAYMENT - THANK YOU", "CITI AUTOPAY PAYMENT", "AMEX EPAYMENT ACH PMT",
                      "CAPITAL ONE MOBILE PMT", "DISCOVER E-PAYMENT", "APPLECARD GSBANK PAYMENT"] {
            XCTAssertTrue(BankSync.looksLikeTransfer(payee), payee)
        }
        for bill in ["VERIZON AUTOPAY", "DUKE ENERGY ONLINE PAYMENT", "CON ED OF NY BILL PAYMENT",
                     "ELECTRICITY PAYMENT", "CONED ONLINE PYMT", "GEICO ACH PMT", "STATE FARM AUTOMATIC PAYMENT",
                     "ZELLE PAYMENT TO CHASE SMITH"] {
            XCTAssertFalse(BankSync.looksLikeTransfer(bill), bill)
        }
    }

    func testPaymentPairsEvenWhenTheCardSideIsAlreadyKnown() {
        var data = BudgetData()
        data.accounts = [
            Account(id: "chk", name: "Checking", institution: "Ally Bank", kind: .checking, balance: 0),
            Account(id: "card", name: "Gold", institution: "Robinhood", kind: .credit, balance: 0),
        ]
        let day = Date(timeIntervalSince1970: 1_790_000_000)
        data.transactions = [
            Transaction(id: "out", accountId: "chk", date: day, amount: -48_312, payee: "ACH DEBIT 0099 WEB", categoryId: nil),
            Transaction(id: "in", accountId: "card", date: day.addingTimeInterval(86_400), amount: 48_312,
                        payee: "Payment Thank You", categoryId: nil, isTransfer: true),
            Transaction(id: "rh", accountId: "chk", date: day, amount: -20_000, payee: "ROBINHOOD DES:CARD PYMT", categoryId: nil),
            Transaction(id: "zelle", accountId: "chk", date: day, amount: -5_000, payee: "ZELLE PAYMENT TO ROBINHOOD FAN", categoryId: nil),
        ]
        BankSync.markTransfers(&data)
        let marked = Set(data.transactions.filter(\.isTransfer).map(\.id))
        XCTAssertEqual(marked, ["out", "in", "rh"])
    }

    private func t(_ id: String, _ account: String, _ day: Int, _ amount: Cents, _ payee: String) -> Transaction {
        Transaction(id: id, accountId: account,
                    date: Date(timeIntervalSince1970: 1_790_000_000 + Double(day) * 86_400),
                    amount: amount, payee: payee, categoryId: nil)
    }

    func testCardPaymentsAreNotSpending() {
        var data = BudgetData()
        data.accounts = [
            Account(id: "chk", name: "Checking", institution: "Chase", kind: .checking, balance: 0),
            Account(id: "card", name: "Gold Card", institution: "Robinhood", kind: .credit, balance: 0),
        ]
        data.transactions = [
            // Matching pair with bank-specific wording nobody could guess.
            t("1", "chk", 0, -123_456, "ONLINE TRANSFER TO XXXX9921"),
            t("2", "card", 2, 123_456, "PYMT RCVD"),
            // Pair without any keywords at all: matched by amount and dates.
            t("3", "chk", 10, -98_765, "WEB ID 0012345"),
            t("4", "card", 11, 98_765, "THANKS"),
            // Card payment wording.
            t("5", "chk", 20, -50_000, "ROBINHOOD DES:CARD PYMT ID:123"),
            // Bills paid from checking stay spending.
            t("6", "chk", 21, -8_800, "VERIZON WIRELESS AUTOPAY"),
            t("7", "chk", 22, -12_000, "DUKE ENERGY ONLINE PAYMENT"),
            // A refund equal to a purchase weeks apart is not a pair.
            t("8", "card", 40, -4_200, "TARGET"),
            t("9", "chk", 80, 4_200, "TARGET REFUND"),
        ]
        BankSync.markTransfers(&data)
        let transfers = Set(data.transactions.filter(\.isTransfer).map(\.id))
        XCTAssertEqual(transfers, ["1", "2", "3", "4", "5"])
    }

    func testNotSpendingChoiceIsRemembered() {
        var data = BudgetData()
        data.accounts = [Account(id: "chk", name: "Checking", institution: "Chase", kind: .checking, balance: 0)]
        data.transactions = [t("1", "chk", 0, -1_000, "ZELLE TO MOM"), t("2", "chk", 30, -2_000, "ZELLE TO MOM")]
        let store = BudgetStore(data: data, isDemo: true)
        store.categorize("1", as: BankSync.transferCategory)
        XCTAssertTrue(store.data.transactions.allSatisfy(\.isTransfer))
        XCTAssertTrue(store.uncategorized.isEmpty)
    }
}

final class CategoryTests: XCTestCase {
    func testSuggestionsAndCreatingCategories() {
        var data = BudgetData()
        data.accounts = [Account(id: "c", name: "Card", institution: "X", kind: .credit, balance: 0)]
        let day: TimeInterval = 86_400
        data.transactions = [
            Transaction(id: "1", accountId: "c", date: Date(timeIntervalSince1970: 1_790_000_000), amount: -4_000, payee: "PLANET FITNESS #12", categoryId: nil),
            Transaction(id: "2", accountId: "c", date: Date(timeIntervalSince1970: 1_790_000_000 + day), amount: -2_500, payee: "CHEWY.COM", categoryId: nil),
            Transaction(id: "3", accountId: "c", date: Date(timeIntervalSince1970: 1_790_000_000 + 2 * day), amount: -1_000, payee: "LOCAL BAKERY", categoryId: nil),
            Transaction(id: "4", accountId: "c", date: Date(timeIntervalSince1970: 1_790_000_000 + 3 * day), amount: -1_100, payee: "LOCAL BAKERY", categoryId: nil),
            Transaction(id: "5", accountId: "c", date: Date(timeIntervalSince1970: 1_790_000_000 + 4 * day), amount: -1_200, payee: "LOCAL BAKERY", categoryId: nil),
        ]
        let store = BudgetStore(data: data, isDemo: true)
        let names = Set(store.suggestedCategories.map(\.name))
        XCTAssertTrue(names.isEmpty, "Fitness and Pets are standard now, and a repeated store is not a category")

        // Cleaning up a store-named category from 0.28.
        var old = data
        old.categories.append(Category(id: "tesla-ab12", name: "Tesla", group: "Everyday"))
        old.categories.append(Category(id: "pets-cd34", name: "Pets", group: "Everyday"))
        old.rules = [PayeeRule(payeeKey: "tesla supercharger", categoryId: "tesla-ab12")]
        old.transactions += [
            Transaction(id: "6", accountId: "c", date: Date(timeIntervalSince1970: 1_790_000_000), amount: -1_000,
                        payee: "TESLA SUPERCHARGER", categoryId: "tesla-ab12"),
            Transaction(id: "7", accountId: "c", date: Date(timeIntervalSince1970: 1_790_000_000), amount: -2_000,
                        payee: "PETSMART", categoryId: "pets-cd34"),
        ]
        BudgetStore.removeStoreNamedCategories(&old)
        XCTAssertNil(old.categories.first { $0.name == "Tesla" })
        XCTAssertNotNil(old.categories.first { $0.name == "Pets" }, "kinds of spending stay")
        XCTAssertTrue(old.rules.isEmpty)
        XCTAssertEqual(old.transactions.first { $0.id == "6" }?.categoryId, "gas", "Tesla charging is gas & auto")
        XCTAssertEqual(old.transactions.first { $0.id == "7" }?.categoryId, "pets-cd34")

        XCTAssertEqual(BankSync.categorize(payee: "PLANET FITNESS #12", amount: -4_000, rules: []), "fitness")
        XCTAssertEqual(BankSync.categorize(payee: "CHEWY.COM", amount: -2_500, rules: []), "pets")
    }
}

final class CardTests: XCTestCase {
    func testCardChargedPaidAndGrowth() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        func d(_ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: 12))! }
        var data = BudgetData()
        // Owes $900 today.
        data.accounts = [Account(id: "card", name: "Gold Card", institution: "Robinhood", kind: .credit, balance: -90_000)]
        data.transactions = [
            Transaction(id: "a", accountId: "card", date: d(7, 10), amount: -30_000, payee: "Target", categoryId: "shopping"),
            Transaction(id: "b", accountId: "card", date: d(8, 10), amount: -40_000, payee: "Target", categoryId: "shopping"),
            Transaction(id: "c", accountId: "card", date: d(9, 10), amount: -50_000, payee: "Target", categoryId: "shopping"),
            Transaction(id: "d", accountId: "card", date: d(9, 20), amount: 30_000, payee: "PAYMENT THANK YOU", categoryId: nil, isTransfer: true),
            Transaction(id: "e", accountId: "card", date: d(10, 5), amount: -20_000, payee: "Kroger", categoryId: "groceries"),
            Transaction(id: "f", accountId: "card", date: d(10, 8), amount: 10_000, payee: "PAYMENT THANK YOU", categoryId: nil, isTransfer: true),
        ]
        let store = BudgetStore(data: data, isDemo: true)
        store.calendar = cal
        store.now = { d(10, 15) }
        let card = store.creditCards[0]
        XCTAssertEqual(store.cardMonth(card, store.currentMonth), CardMonth(charged: 20_000, paid: 10_000))
        let health = store.cardHealth(card)
        XCTAssertEqual(health.owedNow, 90_000)
        XCTAssertFalse(health.paysInFull, "paid $100 against $500 charged in September")
        XCTAssertGreaterThan(health.growthSinceThreeMonths, 10_000)
        XCTAssertEqual(store.growingCards.count, 1)
        // Payments are not spending; card purchases count once, in their categories.
        XCTAssertEqual(store.spent("shopping", in: store.month(-1, from: store.currentMonth)), 50_000)
    }
}

final class SavingsTests: XCTestCase {
    func testMostYouCanSaveIsTheCapOnFlexibleSpending() {
        let s = store()
        let most = s.maxSavings(in: s.currentMonth)
        XCTAssertGreaterThan(most, 0)
        let limits = s.suggestedLimits(toSave: most + 100_000, in: s.currentMonth)
        XCTAssertLessThanOrEqual(s.savings(of: limits, in: s.currentMonth), most)
    }

    private func store() -> BudgetStore {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        func d(_ m: Int, _ day: Int) -> Date { cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: 12))! }
        var data = BudgetData()
        data.accounts = [Account(id: "c", name: "Card", institution: "X", kind: .credit, balance: 0)]
        var txns: [Transaction] = []
        // Usual: shopping $400, dining $300, rent $2000 (bills are never cut).
        for m in 7...9 {
            txns.append(Transaction(id: "s\(m)", accountId: "c", date: d(m, 5), amount: -40_000, payee: "Target", categoryId: "shopping"))
            txns.append(Transaction(id: "d\(m)", accountId: "c", date: d(m, 6), amount: -30_000, payee: "Chipotle", categoryId: "dining"))
            txns.append(Transaction(id: "r\(m)", accountId: "c", date: d(m, 1), amount: -200_000, payee: "Rent", categoryId: "housing"))
        }
        data.transactions = txns
        let s = BudgetStore(data: data, isDemo: true)
        s.calendar = cal
        s.now = { d(10, 2) }
        return s
    }

    func testSuggestionsCutOnlyFlexibleSpendingAndMeetTheGoal() {
        let s = store()
        let limits = s.suggestedLimits(toSave: 21_000, in: s.currentMonth)
        XCTAssertNil(limits["housing"], "bills aren't cut")
        // Shopping and dining are equally flexible: $210 split in proportion.
        XCTAssertEqual(limits["shopping"], 28_000)
        XCTAssertEqual(limits["dining"], 21_000)
        XCTAssertGreaterThanOrEqual(s.savings(of: limits, in: s.currentMonth), 21_000)
    }

    func testCutsNeverExceedSixtyPercentUnlessSkipped() {
        let s = store()
        let limits = s.suggestedLimits(toSave: 1_000_000, in: s.currentMonth)
        XCTAssertEqual(limits["shopping"], 16_000) // 40% of $400 kept
    }

    func testPlanOnlyChangesItsMonth() {
        let s = store()
        s.setLimit("shopping", 40_000)
        s.data.plan = SavingsPlan(month: s.currentMonth, goal: 40_000, limits: ["shopping": 0])
        let shopping = s.category("shopping")!
        XCTAssertEqual(s.limit(shopping, in: s.currentMonth), 0)
        XCTAssertEqual(s.limit(shopping, in: s.month(1, from: s.currentMonth)), 40_000)
        XCTAssertEqual(s.savings(of: s.plan!.limits, in: s.currentMonth), 40_000)
    }

    func testCardFeesAreSortedAndAimForZero() {
        XCTAssertEqual(BankSync.categorize(payee: "INTEREST CHARGE ON PURCHASES", amount: -1_234, rules: []), "fees")
        XCTAssertEqual(BankSync.categorize(payee: "LATE FEE", amount: -3_900, rules: []), "fees")
        let s = store()
        XCTAssertTrue(s.category("fees")!.aimsForZero)
        XCTAssertFalse(s.topCategories(in: s.currentMonth).contains { $0.id == "fees" })
    }
}

final class TrendsTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    /// June–November 2026: groceries $400 a month then $700 in October,
    /// dining $100, rent $2,000, $5,000 pay, and a $900 trip in August.
    private func trendStore() -> BudgetStore {
        var data = BudgetData()
        data.people = People(p1: "Ron", p2: "Ana")
        data.accounts = [
            Account(id: "r", name: "Ron Checking", institution: "Chase", kind: .checking, balance: 0, owner: .p1),
            Account(id: "a", name: "Ana Checking", institution: "BofA", kind: .checking, balance: 0, owner: .p2),
        ]
        var n = 0
        func add(_ account: String, _ m: Int, _ d: Int, _ amount: Cents, _ payee: String, _ category: String, trip: String? = nil) {
            n += 1
            data.transactions.append(Transaction(id: "t\(n)", accountId: account, date: date(2026, m, d), amount: amount,
                                                 payee: payee, categoryId: category, tripId: trip))
        }
        for m in 6...11 {
            add("r", m, 3, -200_000, "Parkview Apts", "housing")
            add("r", m, 10, 500_000, "Payroll", "income")
        }
        for m in 6...9 { add("r", m, 6, -40_000, "Kroger", "groceries") }
        add("r", 10, 6, -70_000, "Costco", "groceries")
        add("r", 11, 6, -10_000, "Kroger", "groceries")
        for m in 6...10 { add("a", m, 5, -10_000, "Chipotle", "dining") }
        add("r", 8, 20, -90_000, "JetBlue", "travel", trip: "miami")
        let store = BudgetStore(data: data, isDemo: true)
        store.calendar = calendar
        store.now = { self.date(2026, 11, 15) }
        return store
    }

    func testTrendsCompareMonthsWithoutTrips() {
        let s = trendStore()
        let totals = s.monthTotals(endingAt: s.currentMonth)
        // Nothing before the history starts; the trip stays out of August.
        XCTAssertEqual(totals.map(\.spent), [250_000, 250_000, 250_000, 250_000, 280_000, 210_000])
        XCTAssertEqual(totals.first?.month, s.monthStart(date(2026, 6, 1)))
        XCTAssertEqual(totals.last?.income, 500_000)

        // October: groceries $300 over their usual $400; steady dining and rent aren't news.
        let changes = s.categoryChanges(in: s.lastFinishedMonth)
        XCTAssertEqual(changes.map(\.category.id), ["groceries"])
        XCTAssertEqual(changes.first?.usual, 40_000)
        XCTAssertEqual(changes.first?.diff, 30_000)

        // Five finished months: the last three average $2,600.
        let note = BudgetStore.spendingNote(totals.filter { $0.month < s.currentMonth })
        XCTAssertEqual(note, "About \(Money.short(260_000)) a month over the last 3 months.")

        let trends = s.categoryTrends(endingAt: s.lastFinishedMonth)
        XCTAssertEqual(trends.map(\.category.id), ["housing", "groceries", "dining"])
        XCTAssertEqual(trends.first { $0.category.id == "dining" }?.average, 10_000)
    }

    func testSpendingNoteComparesWithTheThreeMonthsBefore() {
        let months = (0..<6).map { i in MonthTotal(month: date(2026, 1 + i, 1), spent: i < 3 ? 300_000 : 270_000, income: 0) }
        XCTAssertEqual(BudgetStore.spendingNote(months),
                       "About \(Money.short(270_000)) a month lately, \(Money.short(30_000)) less than the three months before.")
        let steady = months.map { MonthTotal(month: $0.month, spent: 300_000, income: 0) }
        XCTAssertEqual(BudgetStore.spendingNote(steady),
                       "About \(Money.short(300_000)) a month lately, steady with the three months before.")
        XCTAssertNil(BudgetStore.spendingNote(Array(months.prefix(1))))
    }

    func testYearInReviewAddsUpTheYearSoFar() {
        let s = trendStore()
        // October's plan was $650 and $800 went; September's was kept too.
        let plan: [String: Cents] = ["groceries": 50_000, "dining": 15_000]
        s.data.originalLimits = [BudgetStore.monthKey(s.month(-1, from: s.currentMonth)): plan,
                                 BudgetStore.monthKey(s.month(-2, from: s.currentMonth)): plan]
        XCTAssertEqual(s.reviewYears, [2026])
        XCTAssertEqual(s.defaultReviewYear, 2026)

        let year = s.yearReview(2026)
        XCTAssertFalse(year.isOver)
        XCTAssertEqual(year.months.count, 6)          // June (history starts) through November
        XCTAssertEqual(year.finishedMonths.count, 5)
        XCTAssertEqual(year.income, 3_000_000)
        XCTAssertEqual(year.spent, 1_580_000)         // bills, everyday and the trip
        XCTAssertEqual(year.trips, 90_000)
        XCTAssertEqual(year.leftOver, 1_420_000)
        XCTAssertEqual(year.monthlyAverage, 256_000)  // finished months, no trips
        XCTAssertEqual(year.categories.map(\.category.id), ["housing", "groceries", "dining"])
        XCTAssertEqual(year.categories.map(\.spent), [1_200_000, 240_000, 50_000])
        XCTAssertEqual(year.highest?.month, s.monthStart(date(2026, 10, 1)))
        XCTAssertEqual(year.highest?.spent, 280_000)
        XCTAssertEqual(year.lowest?.spent, 250_000)
        XCTAssertEqual(year.monthsWithPlan, 2)
        XCTAssertEqual(year.monthsOnPlan, 1)
        XCTAssertEqual(year.byOwner[.p2], 50_000)
        XCTAssertEqual(year.fees, 0)
        // Biggest purchases skip bills: rent would always win.
        XCTAssertEqual(year.biggest.map(\.payee), ["JetBlue", "Costco", "Kroger"])
    }

    /// The year's ring: slices add up to exactly what the year says was spent,
    /// trips get one slice, and the small ones fold into "Everything else".
    func testYearRingAddsUpToTheYearsSpending() {
        let s = trendStore()
        let year = s.yearReview(2026)
        let slices = s.yearSlices(year)
        XCTAssertEqual(slices.reduce(0) { $0 + $1.amount }, year.spent)
        XCTAssertEqual(slices.map(\.id), ["housing", "groceries", "trips", "dining"])
        XCTAssertEqual(slices.first { $0.id == "trips" }?.amount, year.trips)
        XCTAssertNil(slices.first { $0.id == "trips" }?.categoryId)
        XCTAssertEqual(slices.map(\.amount), slices.map(\.amount).sorted(by: >), "biggest first")

        let top = s.yearSlices(year, top: 2)
        XCTAssertEqual(top.map(\.id), ["housing", "groceries", "others"])
        XCTAssertEqual(top.reduce(0) { $0 + $1.amount }, year.spent)
        XCTAssertEqual(s.yearSlices(year, top: 3).count, 4, "one slice left over isn't folded")

        // Purchases: money out in the year's months, nothing else.
        let count = s.spendingTransactions.filter { t in t.amount < 0 && year.months.contains { s.isInMonth(t.date, $0) } }.count
        XCTAssertEqual(s.yearPurchaseCount(year), count)
        XCTAssertGreaterThan(count, 0)
    }

    // MARK: Saved = income − spent (measure)

    /// $320 savings and a $300 trip fund; two savings accounts.
    private func onePotStore() -> BudgetStore {
        var data = BudgetData()
        data.accounts = [
            Account(id: "chk", name: "Checking", institution: "Harbor Bank", kind: .checking, balance: 0),
            Account(id: "sv1", name: "Savings", institution: "Harbor Bank", kind: .savings, balance: 0),
            Account(id: "sv2", name: "Rainy Day", institution: "Lakeside Credit Union", kind: .savings, balance: 0),
        ]
        data.priorities = Priorities(savings: 32_000)
        data.tripFund = TripFund(monthly: 30_000, start: date(2026, 6, 1))
        let store = BudgetStore(data: data, isDemo: true)
        store.calendar = calendar
        store.now = { self.date(2026, 11, 20) }
        return store
    }

    private func add(_ s: BudgetStore, _ id: String, _ account: String, _ m: Int, _ amount: Cents, _ payee: String,
                     _ category: String?, trip: String? = nil, transfer: Bool = false) {
        s.data.transactions.append(Transaction(id: id, accountId: account, date: date(2026, m, 4), amount: amount,
                                               payee: payee, categoryId: category, tripId: trip, isTransfer: transfer))
    }

    /// Saved is what came in and wasn't spent, moved to savings or not; a
    /// trip paid from savings brings it down.
    func testSavingsIsWhatWasntSpentWhereverItSits() {
        let s = onePotStore()
        let october = s.monthStart(date(2026, 10, 1))
        add(s, "pay", "chk", 10, 500_000, "Payroll", "income")
        add(s, "food", "chk", 10, -150_000, "Kroger", "groceries")
        XCTAssertEqual(s.saved(in: october), 350_000)
        // Moving some of it to savings doesn't change what was saved.
        add(s, "mv1", "chk", 10, -62_000, "Online Transfer", nil, transfer: true)
        add(s, "mv2", "sv1", 10, 62_000, "Online Transfer", nil, transfer: true)
        XCTAssertEqual(s.saved(in: october), 350_000)
        XCTAssertEqual(s.savedAndInvested(in: october), 62_000, "what was moved, shown on its own")
        // A trip paid out of savings is spending: savings goes down by it.
        add(s, "out", "sv2", 10, -200_000, "Online Transfer", nil, transfer: true)
        add(s, "in", "chk", 10, 200_000, "Online Transfer", nil, transfer: true)
        add(s, "trip", "chk", 10, -200_000, "Island Air", "travel", trip: "beach")
        XCTAssertEqual(s.saved(in: october), 150_000)
        // Cash flow, the recap and the year all say the same.
        XCTAssertEqual(s.cashFlow([october]).saved, 150_000)
        XCTAssertEqual(s.leftOver(in: october), 150_000)
        XCTAssertEqual(s.takeHomeSplit(in: october).saved, 150_000)
    }

    // MARK: Cash flow, bills calendar, net worth, notes, export

    /// Cash flow: both sides add up; spending matches what every other screen
    /// calls "spent"; what's not spent or saved is left over.
    func testCashFlowBothSidesAddUp() {
        let s = trendStore()
        let october = s.cashFlow([s.month(-1, from: s.currentMonth)])
        XCTAssertEqual(october.income, 500_000)
        XCTAssertEqual(october.spent, s.totalSpent(in: s.month(-1, from: s.currentMonth), includeTrips: true))
        XCTAssertEqual(october.sources.map(\.id), ["income"])
        XCTAssertEqual(october.uses.map(\.id), ["housing", "groceries", "dining", "saved"])
        XCTAssertEqual(october.uses.map(\.amount), [200_000, 70_000, 10_000, 220_000])
        XCTAssertEqual(october.uses.reduce(0) { $0 + $1.amount }, october.total)

        let year = s.cashFlow(s.months(for: .yearSoFar))
        XCTAssertEqual(year.income, s.yearReview(2026).income)
        XCTAssertEqual(year.spent, s.yearReview(2026).spent)
        XCTAssertEqual(year.uses.filter { $0.kind == .spending }.reduce(0) { $0 + $1.amount }, year.spent)
        XCTAssertEqual(year.uses.reduce(0) { $0 + $1.amount }, year.total)
        XCTAssertEqual(year.leftOver, s.yearReview(2026).leftOver)
        XCTAssertEqual(s.months(for: .thisMonth), [s.currentMonth])
    }

    /// More out than in: the gap is a source ("From savings or cards"), never
    /// a negative "left over".
    func testCashFlowShowsAShortfallAsASource() {
        let s = trendStore()
        s.data.transactions.append(Transaction(id: "big", accountId: "r", date: date(2026, 11, 12), amount: -600_000,
                                               payee: "Harbor Furniture", categoryId: "shopping"))
        let november = s.cashFlow([s.currentMonth])
        XCTAssertEqual(november.sources.map(\.id), ["income", "short"])
        XCTAssertEqual(november.sources[1].amount, november.spent - november.income)
        XCTAssertFalse(november.uses.contains { $0.kind == .saved }, "nothing saved in a month that took from savings")
        XCTAssertEqual(november.uses.reduce(0) { $0 + $1.amount }, november.total)
        XCTAssertLessThan(november.leftOver, 0)
    }

    /// The calendar holds the same bills as the Bills list: paid ones on the
    /// day paid, the rest on the day due, each once.
    func testBillCalendarMatchesTheBillsList() {
        let s = trendStore()
        let days = s.billCalendar()
        let onCalendar = days.values.flatMap { $0 }
        let bills = s.recurringCharges().filter { b in
            (b.paidThisMonth ? b.lastDate : b.dueDate).map { s.isInMonth($0, s.currentMonth) } ?? false
        }
        XCTAssertEqual(Set(onCalendar.map(\.id)), Set(bills.map(\.id)))
        XCTAssertEqual(onCalendar.count, bills.count)
        XCTAssertTrue(days[3]?.contains { $0.name.contains("Parkview") && $0.paidThisMonth } ?? false, "rent, paid on the 3rd")
    }

    /// Net worth over time ends at today's net worth; earlier months undo the
    /// transactions since, unless Upside saw that month at the bank.
    func testNetWorthHistoryGoesBackFromToday() {
        let s = trendStore()
        s.data.accounts[0].balance = 1_000_000
        let history = s.netWorthHistory()
        XCTAssertEqual(history.first?.month, s.monthStart(date(2026, 6, 1)), "starts with the history")
        XCTAssertEqual(history.last?.value, s.netWorth)
        XCTAssertEqual(history.last?.estimated, false)
        // November so far: rent -$2,000, pay +$5,000, groceries -$100.
        XCTAssertEqual(history[history.count - 2].value, 1_000_000 - 290_000)
        XCTAssertEqual(history[history.count - 2].estimated, true)

        s.data.netWorthByMonth = [BudgetStore.monthKey(s.month(-1, from: s.currentMonth)): 800_000]
        XCTAssertEqual(s.netWorthHistory()[history.count - 2].value, 800_000)
        XCTAssertEqual(s.netWorthHistory()[history.count - 2].estimated, false)

        s.recordNetWorth()
        XCTAssertEqual(s.data.netWorthByMonth?[BudgetStore.monthKey(s.currentMonth)], 1_000_000)
        // Hidden accounts are out of net worth, so out of its history too.
        s.data.accounts[0].hidden = true
        XCTAssertEqual(s.netWorthHistory().last?.value, 0)
    }

    /// Notes: kept trimmed, cleared when blank, searchable, and one phone's
    /// note survives the other phone's bank sync in a merge.
    func testNotesAreSearchableAndSurviveAMerge() {
        let s = trendStore()
        s.setNote("t1", "  Lease renewal deposit \n")
        XCTAssertEqual(s.data.transactions.first { $0.id == "t1" }?.note, "Lease renewal deposit")
        XCTAssertEqual(s.search("renewal").map(\.id), ["t1"])
        s.setNote("t1", "   ")
        XCTAssertNil(s.data.transactions.first { $0.id == "t1" }?.note)

        let base = s.data
        var noted = base
        noted.transactions[0].note = "Split with roommates"
        var synced = base
        synced.transactions[0].isPending = true
        let merged = BudgetMerge.merge(local: synced, remote: noted, base: base)
        XCTAssertEqual(merged.transactions[0].note, "Split with roommates")
        XCTAssertTrue(merged.transactions[0].isPending)
    }

    /// The export: a header, one row per transaction (one per part when
    /// split), plain amounts that add back up, commas and quotes escaped.
    func testExportIsASpreadsheetThatAddsUp() {
        let s = trendStore()
        s.setNote("t1", "Rent, \"November\"")
        if let i = s.data.transactions.firstIndex(where: { $0.payee == "Costco" }) {
            s.data.transactions[i].splits = [Split(categoryId: "groceries", amount: -50_000),
                                             Split(categoryId: "home", amount: -20_000)]
        }
        let csv = s.exportCSV()
        let lines = csv.split(separator: "\n").map(String.init)
        XCTAssertEqual(lines.first, "Date,Account,Payee,Amount,Category,Trip,Owner,Type,Note")
        XCTAssertEqual(lines.count, 1 + s.data.transactions.count + 1, "the split adds one row")
        XCTAssertTrue(lines.contains { $0.hasSuffix(",\"Rent, \"\"November\"\"\"") }, "quotes doubled, field quoted")
        XCTAssertTrue(lines.contains { $0.contains("Costco,-500.00,") })
        XCTAssertTrue(lines.contains { $0.contains("Costco,-200.00,") })
        XCTAssertTrue(lines.contains { $0.hasPrefix("2026-10-06,") })
        XCTAssertEqual(BudgetStore.plainAmount(-123_456), "-1234.56")
        XCTAssertEqual(BudgetStore.plainAmount(5), "0.05")
        XCTAssertEqual(BudgetStore.csvField("a,b"), "\"a,b\"")
        XCTAssertEqual(BudgetStore.csvField("plain"), "plain")
        // Amounts add back up to the transactions' total.
        let total = lines.dropFirst().compactMap { line -> Cents? in
            let fields = line.split(separator: ",", omittingEmptySubsequences: false)
            return BudgetStore.parseAmount(String(fields[3]).replacingOccurrences(of: "-", with: "")).map { fields[3].hasPrefix("-") ? -$0 : $0 }
        }.reduce(0, +)
        XCTAssertEqual(total, s.data.transactions.reduce(0) { $0 + $1.amount })
    }

    func testJanuaryOpensLastYearAsFinished() {
        let s = trendStore()
        s.now = { self.date(2027, 1, 10) }
        XCTAssertEqual(s.reviewYears, [2026, 2027])
        XCTAssertEqual(s.defaultReviewYear, 2026)
        let year = s.yearReview(2026)
        XCTAssertTrue(year.isOver)
        XCTAssertEqual(year.months.count, 7)          // June–December
        XCTAssertEqual(year.finishedMonths.count, 7)
        XCTAssertEqual(YearReviewView.title(2026, current: s.currentMonth, calendar: s.calendar), "2026 in review")
        XCTAssertEqual(YearReviewView.title(2027, current: s.currentMonth, calendar: s.calendar), "2027 so far")
    }
}

/// Overspending is called out and paid for on purpose, never hidden.
final class OverrunTests: XCTestCase {
    private var calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "America/New_York")!
        return c
    }()

    private func date(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))!
    }

    /// July–October: $5,000 pay on the 10th, dining $500 and shopping $300
    /// a month. October's plan: save $3,900 and pay $300 extra on cards,
    /// leaving exactly $800 for the $500 dining and $300 shopping limits.
    /// By Oct 20 dining is at $600 ($100 over), shopping at $50.
    private func store(savings: Cents = 390_000) -> BudgetStore {
        var data = BudgetData()
        data.people = People(p1: "Ron", p2: "Ana")
        data.accounts = [Account(id: "r", name: "Ron Checking", institution: "Chase", kind: .checking, balance: 0, owner: .p1)]
        var n = 0
        func add(_ m: Int, _ d: Int, _ amount: Cents, _ payee: String, _ category: String) {
            n += 1
            data.transactions.append(Transaction(id: "t\(n)", accountId: "r", date: date(2026, m, d), amount: amount,
                                                 payee: payee, categoryId: category))
        }
        for m in 7...10 { add(m, 10, 500_000, "Payroll", "income") }
        for m in 7...9 {
            add(m, 5, -50_000, "Chipotle", "dining")
            add(m, 6, -30_000, "Target", "shopping")
        }
        add(10, 3, -40_000, "Chipotle", "dining")
        add(10, 15, -20_000, "Nobu", "dining")
        add(10, 6, -5_000, "Target", "shopping")
        let s = BudgetStore(data: data, isDemo: true)
        s.calendar = calendar
        s.now = { self.date(2026, 10, 20) }
        s.setLimit("dining", 50_000)
        s.setLimit("shopping", 30_000)
        s.data.priorities = Priorities(savings: savings, cardPaydown: 30_000, plannedIncome: 500_000)
        return s
    }

    func testOverspendingSaysWhatHasToGiveBottomOfThePlanFirst() {
        let s = store()
        let october = s.currentMonth
        let cost = s.overrunCost(in: october)
        XCTAssertEqual(cost.overruns.map(\.id), ["dining"])
        XCTAssertEqual(cost.total, 10_000)
        XCTAssertEqual(cost.fromUnassigned, 0, "every dollar after savings and cards is in a limit")
        XCTAssertEqual(cost.needed, 10_000)
        XCTAssertEqual(cost.options.map(\.source), [.cards, .savings],
                       "cards before savings; nothing set for trips or goals")
        XCTAssertEqual(cost.options.map(\.amount), [10_000, 10_000])
        XCTAssertEqual(cost.room.map(\.id), ["shopping"])
        // $250 unspent, but $106 of it is Shopping's usual $300 for the last
        // 11 of October's 31 days: $144 is spare, in $10s.
        XCTAssertEqual(cost.room.first?.room, 14_000)
        XCTAssertEqual(s.overrunNote(in: october), "Comes out of cards or savings")
        XCTAssertTrue(s.attention().contains(.over(categoryId: "dining", amount: 10_000)))
    }

    func testAOneTapChangeCanBeUndone() {
        let s = store()
        let october = s.currentMonth
        let before = s.monthPlan(october)
        s.undoable("Savings less") { s.payForOverspending(from: .savings, amount: 5_000, categoryId: nil, in: october) }
        XCTAssertEqual(s.undo?.label, "Savings less")
        XCTAssertNotEqual(s.monthPlan(october).toSpend, before.toSpend)
        s.undoLast()
        XCTAssertEqual(s.monthPlan(october).toSpend, before.toSpend, "exactly as before")
        XCTAssertNil(s.undo)
        s.undoLast()   // nothing to undo: no change
        XCTAssertEqual(s.monthPlan(october).toSpend, before.toSpend)
    }

    func testTheLastChoiceComesFirstNextTime() {
        let s = store()
        let october = s.currentMonth
        s.payForOverspending(from: .savings, amount: 3_000, categoryId: "dining", in: october)
        // $70 still short: savings, chosen last time, is offered first.
        XCTAssertEqual(s.overrunCost(in: october).options.first?.source, .savings)
        XCTAssertFalse(s.overrunCost(in: october).options.contains { $0.source == .room },
                       "lowering other limits is Adjust limit's job")
    }

    func testChoicesFromTheSameSourceAddUpToOneLine() {
        let s = store()
        let october = s.currentMonth
        s.payForOverspending(from: .cards, amount: 4_000, categoryId: "dining", in: october)
        s.payForOverspending(from: .room, amount: 2_000, categoryId: "dining", in: october)
        s.payForOverspending(from: .cards, amount: 6_000, categoryId: "dining", in: october)
        s.payForOverspending(from: .room, amount: 1_000, categoryId: "dining", in: october)
        XCTAssertEqual(s.overrunCuts(in: october).count, 2, "one per source")
        let groups = s.overrunCutsBySource(in: october)
        XCTAssertEqual(groups.map(\.source), [.room, .cards])
        XCTAssertEqual(groups.map(\.amount), [3_000, 10_000])
        XCTAssertEqual(groups[0].lowered["shopping"], 3_000)
        XCTAssertEqual(s.limit(s.category("shopping")!, in: october), 27_000)

        // Undo puts all of it back.
        s.undoOverspending(from: .room, in: october)
        XCTAssertEqual(s.limit(s.category("shopping")!, in: october), 30_000)
        s.undoOverspending(from: .cards, in: october)
        XCTAssertTrue(s.overrunCuts(in: october).isEmpty)
    }

    func testALimitLoweredToZeroCountsAsZeroEverywhere() {
        // Choosing what gives can lower a limit to $0. Budget, Plan and
        // Over the plan all count it as $0, not as the category's usual,
        // or Plan says "more than you have" with nothing left to choose.
        let s = store()
        let october = s.currentMonth
        s.data.plan = SavingsPlan(month: october, goal: 0, limits: ["shopping": 0])
        XCTAssertEqual(s.limit(s.category("shopping")!, in: october), 0)
        XCTAssertEqual(s.committedSpending(in: october), s.overrunCost(in: october).committed)
        XCTAssertEqual(s.committedSpending(limits: ["dining": 50_000, "shopping": 0], in: october),
                       60_000 + 5_000, "dining's $600 spent, shopping's $50 spent past its $0")
    }

    func testWhatHasToGiveIsRoundedLikeTheOverrunItself() {
        // $4.30 over reads "$4 over" and asks for $4, not $5.
        let s = store()
        let october = s.currentMonth
        s.data.priorities?.savings -= 10_000 - 430   // $4.30 short instead of $100
        XCTAssertEqual(s.overrunCost(in: october).needed, 400)
        XCTAssertNil(s.overrunCost(in: october).options.first { $0.source == .room },
                       "lowering other limits isn't a choice here any more")
        // Paying the $4 leaves 30¢: nothing left to choose.
        s.payForOverspending(from: .cards, amount: 400, categoryId: "dining", in: october)
        XCTAssertEqual(s.overrunCost(in: october).needed, 0)
        XCTAssertTrue(s.overrunCost(in: october).options.isEmpty)
    }

    func testPayingWithCardsChangesThisMonthOnlyAndDiningStaysOver() {
        let s = store()
        let october = s.currentMonth
        let before = s.monthPlan(october)
        s.payForOverspending(from: .cards, amount: 10_000, categoryId: "dining", in: october)

        let after = s.monthPlan(october)
        XCTAssertEqual(after.cardPaydown, 20_000)
        XCTAssertEqual(after.savings, before.savings, "savings untouched")
        XCTAssertEqual(after.toSpend, before.toSpend + 10_000)
        XCTAssertEqual(s.data.priorities?.cardPaydown, 30_000, "the standing amount stays")
        XCTAssertEqual(s.limit(s.category("dining")!, in: october), 50_000, "the limit isn't raised")
        XCTAssertEqual(s.overruns(in: october).first?.over, 10_000, "over stays over")

        let cost = s.overrunCost(in: october)
        XCTAssertEqual(cost.paid, 10_000)
        XCTAssertEqual(cost.needed, 0)
        XCTAssertTrue(cost.options.isEmpty)
        XCTAssertEqual(s.cutsSummary(in: october), "paid \(Money.short(10_000)) less on cards")
        XCTAssertEqual(s.overrunNote(in: october), "Paid for: paid \(Money.short(10_000)) less on cards")

        // Undo puts it back.
        s.undoOverspendingCut(cost.cuts[0].id, in: october)
        XCTAssertEqual(s.monthPlan(october).cardPaydown, 30_000)
        XCTAssertEqual(s.overrunCost(in: october).needed, 10_000)

        // Two choices read as one sentence, savings last.
        s.payForOverspending(from: .savings, amount: 5_000, categoryId: "dining", in: october)
        s.payForOverspending(from: .cards, amount: 5_000, categoryId: "dining", in: october)
        XCTAssertEqual(s.cutsSummary(in: october), "saved \(Money.short(5_000)) less than planned and paid \(Money.short(5_000)) less on cards")

        // November is back to the plan.
        s.now = { self.date(2026, 11, 3) }
        XCTAssertEqual(s.monthPlan(s.currentMonth).cardPaydown, 30_000)
        XCTAssertEqual(s.monthPlan(s.currentMonth).savings, 390_000)
        XCTAssertEqual(s.cutsSummary(in: october), "saved \(Money.short(5_000)) less than planned and paid \(Money.short(5_000)) less on cards", "October's recap keeps it")
    }

    func testMoneyNotInALimitCoversItFirst() {
        let s = store(savings: 380_000)   // $100 not in any limit
        let october = s.currentMonth
        let cost = s.overrunCost(in: october)
        XCTAssertEqual(cost.fromUnassigned, 10_000)
        XCTAssertEqual(cost.needed, 0)
        XCTAssertEqual(s.overrunNote(in: october), "Money not in a limit covers it: \(Money.short(10_000)) less left at month end")
    }

    func testBusinessPurchasesAreNeverOverspending() {
        let s = store()
        let october = s.currentMonth
        // Nobu was a work dinner: it leaves Dining, so nothing is over.
        let nobu = s.data.transactions.first { $0.payee == "Nobu" }!.id
        s.setBusiness(nobu, true)
        XCTAssertTrue(s.overruns(in: october).isEmpty)
        XCTAssertEqual(s.overrunCost(in: october).needed, 0)
    }

    func testBusinessCarriedOnACardIsntCardPaydown() {
        let s = store()
        s.data.accounts.append(Account(id: "c", name: "Card", institution: "Chase", kind: .credit, balance: -50_000, owner: .p1))
        s.data.transactions.append(Transaction(id: "b", accountId: "c", date: date(2026, 9, 12), amount: -20_000,
                                               payee: "Delta", categoryId: "travel"))
        s.setBusiness("b", true)
        XCTAssertEqual(s.businessOnCards, 20_000)
        XCTAssertEqual(s.cardsCarried, 30_000, "the $200 work flight is paid back, not paid down")
    }

    func testOnPaceToGoOverIsCalledOutBeforeItHappens() {
        let s = store()
        s.data.transactions.removeAll { $0.payee == "Nobu" }
        s.now = { self.date(2026, 10, 10) }
        // $400 of dining by the 10th: about $1,240 by month end.
        let pace = s.onPaceToGoOver(in: s.currentMonth)
        XCTAssertEqual(pace.first?.id, "dining")
        XCTAssertEqual(pace.first?.over, 74_000)
        XCTAssertTrue(s.attention().contains(.onPace(categoryId: "dining", amount: 74_000)))
        XCTAssertFalse(s.spareCovers(74_000, in: s.currentMonth))
        // The first week is too early to call a pace.
        s.now = { self.date(2026, 10, 5) }
        XCTAssertTrue(s.onPaceToGoOver(in: s.currentMonth).isEmpty)
    }

    func testLoweringRoomLeftKeepsTheOverrunAndUndoPutsItBack() {
        let s = store()
        let october = s.currentMonth
        let shopping = s.category("shopping")!
        XCTAssertEqual(s.roomToLower(10_000, in: october).map { $0.1 }, [10_000])
        s.payForOverspending(from: .room, amount: 10_000, categoryId: "dining", in: october)
        XCTAssertEqual(s.limit(shopping, in: october), 20_000, "lowered for October")
        XCTAssertEqual(shopping.limit, 30_000, "the standing limit stays")
        XCTAssertEqual(s.overruns(in: october).first?.over, 10_000, "dining stays over")
        XCTAssertEqual(s.overrunCost(in: october).needed, 0)
        XCTAssertEqual(s.monthPlan(october).savings, 390_000, "savings untouched")
        XCTAssertEqual(s.cutsSummary(in: october), "lowered limits with room left by \(Money.short(10_000))")

        s.undoOverspendingCut(s.overrunCuts(in: october)[0].id, in: october)
        XCTAssertEqual(s.limit(shopping, in: october), 30_000)
        XCTAssertNil(s.plan(for: october)?.limits["shopping"])
        XCTAssertEqual(s.overrunCost(in: october).needed, 10_000)
    }

    func testLimitsPastWhatYouHaveSayWhatHasToGiveWithNothingOver() {
        let s = store()
        let october = s.currentMonth
        s.data.transactions.removeAll { $0.payee == "Nobu" }   // dining $400 of $500
        s.setLimit("groceries", 20_000)                        // $200 more than there is
        XCTAssertTrue(s.overruns(in: october).isEmpty)
        let cost = s.overrunCost(in: october)
        XCTAssertEqual(cost.needed, 20_000)
        XCTAssertEqual(cost.committed, 100_000)
        XCTAssertEqual(cost.options.first?.source, .cards)
        XCTAssertEqual(cost.options.first?.amount, 20_000)
        XCTAssertTrue(s.attention().contains(.limitsOver(amount: 20_000)))
    }

    func testSmallLimitsStillStepDown() {
        // 10% off $30 rounds back to $30; a step is always at least $10.
        XCTAssertEqual(BudgetStore.stepOnce(3_000, toward: 2_000), 2_000)
        XCTAssertEqual(BudgetStore.stepOnce(100_000, toward: 50_000), 90_000)
        XCTAssertEqual(BudgetStore.stepOnce(52_000, toward: 50_000), 50_000)
        var gifts = Category(id: "gifts", name: "Gifts", group: "Everyday")
        gifts.limit = 3_000
        gifts.goalLimit = 2_000
        XCTAssertEqual(store().stepsToGoal(gifts), 1)
    }

    func testPaidForOverspendingLeavesNeedsAttention() {
        let s = store()
        let october = s.currentMonth
        XCTAssertTrue(s.attention().contains(.over(categoryId: "dining", amount: 10_000)))
        s.payForOverspending(from: .cards, amount: 10_000, categoryId: "dining", in: october)
        XCTAssertFalse(s.attention().contains { if case .over = $0 { true } else { false } }, "handled")
        XCTAssertFalse(s.attention().contains { if case .limitsOver = $0 { true } else { false } })
        XCTAssertEqual(s.overruns(in: october).first?.over, 10_000, "still over in Categories")
    }

    func testHiddenRowsComeBackOnlyIfTheyGrow() {
        let s = store()
        let row = BudgetStore.Attention.over(categoryId: "dining", amount: 10_000)
        s.hideAttention(row)
        XCTAssertFalse(s.attention().contains(row))
        // $5 more isn't news; $20 more is.
        s.data.transactions.append(Transaction(id: "x1", accountId: "r", date: date(2026, 10, 18), amount: -500,
                                               payee: "Starbucks", categoryId: "dining"))
        XCTAssertFalse(s.attention().contains { if case .over = $0 { true } else { false } })
        s.data.transactions.append(Transaction(id: "x2", accountId: "r", date: date(2026, 10, 19), amount: -1_500,
                                               payee: "Starbucks", categoryId: "dining"))
        XCTAssertTrue(s.attention().contains(.over(categoryId: "dining", amount: 12_000)))
        // Next month starts clean.
        s.now = { self.date(2026, 11, 20) }
        s.hideAttention(.onPace(categoryId: "dining", amount: 5_000))
        XCTAssertEqual(s.data.hiddenAttention?.keys.count, 1, "October's hidden rows are dropped")
    }

    func testLimitsPastWhatYouHaveShowAfterOverspendingIsPaidFor() {
        let s = store()
        let october = s.currentMonth
        s.payForOverspending(from: .cards, amount: 10_000, categoryId: "dining", in: october)
        s.setLimit("groceries", 20_000)   // $200 more than there is
        XCTAssertTrue(s.attention().contains(.limitsOver(amount: 20_000)))
        XCTAssertFalse(s.attention().contains { if case .over = $0 { true } else { false } })
    }

    func testRaisingALimitHasToFitByLoweringAnother() {
        let s = store()
        s.data.transactions.removeAll { $0.payee == "Nobu" }   // dining $400 of $500: every dollar in a limit
        let october = s.currentMonth
        XCTAssertEqual(s.limitOver("dining", to: 50_000, in: october), 0)
        XCTAssertEqual(s.limitOver("dining", to: 60_000, in: october), 10_000, "$100 more than there is")
        XCTAssertEqual(s.limitOver("dining", to: 60_000, taking: ["shopping": 10_000], in: october), 0)
        XCTAssertEqual(s.limitSpare("dining", to: 40_000, in: october), 10_000, "lowering frees money")

        // Just October: both limits change for the month; standing ones stay.
        s.adjustLimit("dining", to: 60_000, taking: ["shopping": 10_000], thisMonthOnly: true, in: october)
        XCTAssertEqual(s.limit(s.category("dining")!, in: october), 60_000)
        XCTAssertEqual(s.limit(s.category("shopping")!, in: october), 20_000)
        XCTAssertEqual(s.category("dining")!.limit, 50_000)
        XCTAssertEqual(s.category("shopping")!.limit, 30_000)
        XCTAssertEqual(s.monthPlan(october).limitsOverBy, 0)
    }

    func testRaisingALimitFromNowOnChangesTheStandingLimits() {
        let s = store()
        s.data.transactions.removeAll { $0.payee == "Nobu" }
        let october = s.currentMonth
        s.adjustLimit("dining", to: 60_000, taking: ["shopping": 10_000], thisMonthOnly: false, in: october)
        XCTAssertEqual(s.category("dining")!.limit, 60_000)
        XCTAssertEqual(s.category("shopping")!.limit, 20_000)
        s.now = { self.date(2026, 11, 3) }
        XCTAssertEqual(s.limit(s.category("dining")!, in: s.currentMonth), 60_000, "carries into November")
    }

    /// Plan's "money not in any limit" counts overspending, as Budget does,
    /// so saving it can't leave an overrun uncovered.
    func testMoneyNotInALimitLeavesOutWhatOverspendingUsed() {
        let s = store(savings: 380_000)          // $900 to spend, limits $800, dining $100 over
        let october = s.currentMonth
        let limits = ["dining": 50_000, "shopping": 30_000]
        XCTAssertEqual(s.committedSpending(limits: limits, in: october), 90_000, "$800 of limits + $100 past dining's")
        XCTAssertEqual(s.monthPlan(october).toSpend - s.committedSpending(limits: limits, in: october), 0,
                       "nothing left to save: the spare $100 is covering dining")
        XCTAssertEqual(s.overrunCost(in: october).fromUnassigned, 10_000)
        XCTAssertEqual(s.overrunCost(in: october).needed, 0)
    }

    func testBudgetAndPlanCountIncomeTheSameWay() {
        // Extra income counts only once it has a job.
        XCTAssertEqual(BudgetStore.incomeToSpend(expected: 500_000, received: 600_000, used: 0), 500_000)
        XCTAssertEqual(BudgetStore.incomeToSpend(expected: 500_000, received: 600_000, used: 50_000), 550_000)
        XCTAssertEqual(BudgetStore.incomeToSpend(expected: 500_000, received: 300_000, used: 0), 500_000, "usual until it's in")
        XCTAssertEqual(BudgetStore.incomeToSpend(expected: 0, received: 300_000, used: 0), 300_000, "nothing to expect yet")
        let s = store()
        s.data.transactions.append(Transaction(id: "bonus", accountId: "r", date: date(2026, 10, 18), amount: 100_000,
                                               payee: "Bonus", categoryId: "income"))
        XCTAssertEqual(s.monthPlan(s.currentMonth).income, 500_000, "the $1,000 bonus waits for a job")
        XCTAssertEqual(s.monthPlan(s.currentMonth).extraIncome, 100_000)
    }

    func testBudgetCardAndOverspendingCountSpareMoneyTheSameWay() {
        let s = store(savings: 380_000)          // $100 spare, dining $100 over
        let october = s.currentMonth
        XCTAssertEqual(s.committedSpending(in: october), s.overrunCost(in: october).committed)
        XCTAssertEqual(s.monthPlan(october).toSpend - s.committedSpending(in: october), 0, "no spare to save")
    }

    func testStartingAMonthWalksThroughThreeStepsThenGoesAway() {
        let s = store()
        s.now = { self.date(2026, 11, 2) }                    // the first days of November
        guard let start = s.monthStart() else { return XCTFail("offered while November is being planned") }
        XCTAssertFalse(start.incomeChecked)
        XCTAssertFalse(start.planSet)
        XCTAssertTrue(s.attention().contains(.monthStart(done: start.stepsDone)))
        XCTAssertFalse(s.attention().contains { if case .checkIn = $0 { return true } else { return false } },
                       "wrapping up October is its first step, not a second item")

        s.confirmMonthIncome()
        XCTAssertEqual(s.monthStart()?.incomeChecked, true)
        s.confirmMonthPlan()
        XCTAssertNotNil(s.data.originalLimits?[BudgetStore.monthKey(s.currentMonth)], "November's plan is kept for its recap")
        if (s.monthStart()?.wrapUpLeft ?? 0) > 0 {
            s.finishMonthStart()                                // done for now, with October still open
        }
        XCTAssertNil(s.monthStart(), "finished: it leaves Needs attention")
        XCTAssertFalse(s.attention().contains { if case .monthStart = $0 { return true } else { return false } })

        // Not offered once the month is under way.
        let later = store()
        later.now = { self.date(2026, 10, 20) }
        XCTAssertNil(later.monthStart())
    }

    func testRoomLeftKeepsEnoughForTheRestOfTheMonth() {
        // November 20: Gifts has a $300 limit, nothing spent, and usually $150.
        let s = store()
        s.now = { self.date(2026, 11, 20) }
        s.setLimit("gifts", 30_000)
        for m in 8...10 {
            s.data.transactions.append(Transaction(id: "g\(m)", accountId: "r", date: date(2026, m, 12), amount: -15_000,
                                                   payee: "Etsy", categoryId: "gifts"))
        }
        let november = s.currentMonth
        // 10 of 30 days left at $150 a month keeps $50: $250 is spare.
        XCTAssertEqual(s.restOfMonthNeed(s.category("gifts")!, limit: 30_000, in: november), 5_000)
        XCTAssertEqual(s.roomLeft(in: november).first { $0.id == "gifts" }?.room, 25_000)
        // Taking all the room leaves Gifts at $50, not $0.
        s.payForOverspending(from: .room, amount: 1_000_000, categoryId: nil, in: november)
        XCTAssertEqual(s.limit(s.category("gifts")!, in: november), 5_000)
        // On the last day there's nothing left to keep.
        s.now = { self.date(2026, 11, 30) }
        XCTAssertEqual(s.restOfMonthNeed(s.category("gifts")!, limit: 30_000, in: november), 0)
        // A month that's over keeps nothing back.
        XCTAssertEqual(s.restOfMonthNeed(s.category("gifts")!, limit: 30_000, in: s.month(-1, from: november)), 0)
    }

    func testLoweringALimitToPayForOverspendingDoesntSetOffAlerts() {
        let s = store()
        let october = s.currentMonth
        // All of Shopping's room: $140, keeping its usual pace for the rest of October.
        s.payForOverspending(from: .room, amount: 25_000, categoryId: "dining", in: october)
        XCTAssertEqual(s.limit(s.category("shopping")!, in: october), 16_000, "never down to what's already spent")
        XCTAssertFalse(s.pendingLimitAlerts().contains { $0.categoryName == "Shopping" }, "lowered by you, not news")
        XCTAssertTrue(s.pendingLimitAlerts().contains { $0.categoryName == "Dining & Bars" && $0.percent == 100 })
        // Going past the lowered limit is news.
        s.data.transactions.append(Transaction(id: "t-big", accountId: "r", date: date(2026, 10, 19), amount: -20_000,
                                               payee: "Target", categoryId: "shopping"))
        XCTAssertTrue(s.pendingLimitAlerts().contains { $0.categoryName == "Shopping" && $0.percent == 100 })
    }

    func testLastMonthKeepsTheSavingsCardsAndGoalsItHad() {
        let s = store()
        s.saveGoal(Goal(id: "g", name: "Roof", kind: .purchase, target: 1_000_000, monthly: 10_000))
        s.recordMonthSnapshot()
        let october = s.currentMonth
        XCTAssertEqual(s.monthPlan(october).goals, 10_000)

        // November: savings changed while planning; October stays as it was.
        s.now = { self.date(2026, 11, 2) }
        s.data.priorities = Priorities(savings: 100_000, cardPaydown: 0, plannedIncome: 500_000)
        XCTAssertEqual(s.monthPlan(october).savings, 390_000)
        XCTAssertEqual(s.monthPlan(october).cardPaydown, 30_000)
        XCTAssertEqual(s.monthPlan(october).goals, 10_000, "October's goals still count in its wrap-up")
        XCTAssertEqual(s.monthPlan(s.currentMonth).savings, 100_000)
    }

    func testCategoriesSortFourWays() {
        let s = store()                          // dining $600 of $500, shopping $50 of $300
        let october = s.currentMonth
        XCTAssertEqual(s.categoryRows(in: october).map(\.id), ["dining", "shopping"], "closest to the limit by default")
        XCTAssertEqual(s.categoryRows(in: october, sort: .mostLeft).map(\.id), ["shopping", "dining"])
        XCTAssertEqual(s.categoryRows(in: october, sort: .mostSpent).map(\.id), ["dining", "shopping"])
        XCTAssertEqual(s.categoryRows(in: october, sort: .name).map(\.id), ["dining", "shopping"])
        // A category with spending and no limit goes last for "most left".
        s.data.transactions.append(Transaction(id: "k", accountId: "r", date: date(2026, 10, 7), amount: -90_000,
                                               payee: "Gymboree", categoryId: "kids"))
        XCTAssertEqual(s.categoryRows(in: october, sort: .mostLeft).last?.id, "kids")
        XCTAssertEqual(s.categoryRows(in: october, sort: .mostSpent).first?.id, "kids")
    }

    func testTrendsSaysWhatShareOfIncomeIsSpent() {
        let months = (7...9).map { MonthTotal(month: date(2026, $0, 1), spent: 250_000, income: 500_000) }
        XCTAssertEqual(BudgetStore.incomeShareNote(months),
                       "That's about 50% of what comes in (about \(Money.short(500_000)) a month).")
        XCTAssertNil(BudgetStore.incomeShareNote(months.map { MonthTotal(month: $0.month, spent: $0.spent, income: 0) }))
    }

    func testRaisingALimitCanTakeFromCardsOrSavingsRightThere() {
        let s = store()
        s.data.transactions.removeAll { $0.payee == "Nobu" }   // every dollar in a limit
        let october = s.currentMonth
        XCTAssertEqual(s.limitOver("dining", to: 70_000, in: october), 20_000)
        XCTAssertEqual(s.planRoom(in: october).map(\.0), [.cards, .savings])

        // Just October: cards give $200 this month; the standing paydown stays.
        s.adjustLimit("dining", to: 70_000, fromPlan: [.cards: 20_000], thisMonthOnly: true, in: october)
        XCTAssertEqual(s.limit(s.category("dining")!, in: october), 70_000)
        XCTAssertEqual(s.monthPlan(october).cardPaydown, 10_000)
        XCTAssertEqual(s.data.priorities?.cardPaydown, 30_000)
        XCTAssertEqual(s.overrunCost(in: october).needed, 0, "it fits")
    }

    func testRaisingALimitFromNowOnLowersSavingsEveryMonth() {
        let s = store()
        s.data.transactions.removeAll { $0.payee == "Nobu" }
        let october = s.currentMonth
        s.adjustLimit("dining", to: 70_000, fromPlan: [.savings: 20_000], thisMonthOnly: false, in: october)
        XCTAssertEqual(s.category("dining")!.limit, 70_000)
        XCTAssertEqual(s.data.priorities?.savings, 370_000, "every month now")
        XCTAssertTrue(s.overrunCuts(in: october).isEmpty, "a standing change, not a one-month cut")
        XCTAssertEqual(s.overrunCost(in: october).needed, 0)
        XCTAssertFalse(s.canLowerEveryMonth(.goals), "goals only give this month")
    }

    func testAFewDollarsLeftIsUsedUp() {
        XCTAssertTrue(Status(limit: 55_000, left: 100).usedUp, "$1 of $550")
        XCTAssertTrue(Status(limit: 17_000, left: 600).usedUp, "$6 of $170")
        XCTAssertFalse(Status(limit: 200_000, left: 5_000).usedUp, "$50 is still money")
        XCTAssertFalse(Status(limit: 30_000, left: 6_200).usedUp, "$62 of $300")
        XCTAssertFalse(Status(limit: 50_000, left: -100).usedUp, "over is over")
        XCTAssertFalse(Status(limit: 0, left: 0).usedUp, "no limit")
    }

    func testZelleIsSortedByWhoItWentTo() {
        // Each person is their own "store"; the same person matches across bank formats.
        let maria = BudgetStore.payeeKey("ZELLE PAYMENT TO MARIA LOPEZ CONF# T0QX8KD2")
        XCTAssertEqual(maria, "zelle maria lopez")
        XCTAssertEqual(BudgetStore.payeeKey("Zelle payment to Maria Lopez for \"Tutoring\"; Conf# abc123"), maria)
        XCTAssertNotEqual(BudgetStore.payeeKey("ZELLE PAYMENT TO JOHN SMITH CONF# 9XYZ"), maria)
        XCTAssertEqual(BudgetStore.payeeKey("VENMO PAYMENT 1023 JANE DOE"), "venmo jane doe")
        XCTAssertEqual(BudgetStore.payeeKey("ZELLE PAYMENT CONF# 88812"), "zelle", "no name: nothing to learn from")
        XCTAssertEqual(BudgetStore.payeeKey("SQ *BLUE BOTTLE #12"), "sq blue", "stores unchanged")
        XCTAssertEqual(Merchant.clean("ZELLE PAYMENT TO MARIA LOPEZ CONF# T0QX8KD2"), "Zelle · Maria Lopez")

        // Sorting Maria as Kids teaches Maria, not every Zelle.
        var data = BudgetData()
        data.transactions = [
            Transaction(id: "1", accountId: "r", date: date(2026, 10, 2), amount: -20_000,
                        payee: "ZELLE PAYMENT TO MARIA LOPEZ CONF# A1B2", categoryId: "kids"),
            Transaction(id: "2", accountId: "r", date: date(2026, 10, 9), amount: -15_000,
                        payee: "ZELLE PAYMENT TO JOHN SMITH CONF# C3D4", categoryId: nil),
            Transaction(id: "3", accountId: "r", date: date(2026, 10, 16), amount: -20_000,
                        payee: "ZELLE TO MARIA LOPEZ ON 10/16 REF 5566", categoryId: nil),
        ]
        BudgetStore.fillHunches(&data)
        XCTAssertEqual(data.transactions[2].categoryId, "kids", "Maria again")
        XCTAssertEqual(data.transactions[1].autoSort, "unknown", "John: Check these asks")
    }

    func testZelleTransferToAPersonIsSpendingNotATransfer() {
        // Bank of America writes "Zelle Transfer to …": the word "Transfer" isn't a move between your accounts.
        XCTAssertFalse(BankSync.looksLikeTransfer("Zelle Transfer to Pamela Ruiz Conf# 8hj2k"))
        XCTAssertTrue(BankSync.looksLikeTransfer("Online Transfer to SAV ...4410"), "real transfers still are")
        XCTAssertTrue(BankSync.looksLikeTransfer("VENMO CASHOUT"), "moving Venmo money to the bank is")
        XCTAssertEqual(BudgetStore.payeeKey("Zelle Transfer to Pamela Ruiz Conf# 8hj2k"), "zelle pamela ruiz")

        let people = People(p1: "Ron", p2: "Jadira")
        XCTAssertTrue(BudgetStore.isHouseholdPayment("Zelle Transfer to Ronald Tejada", people: people), "between the two of you")
        XCTAssertFalse(BudgetStore.isHouseholdPayment("Zelle Transfer to Pamela Ruiz", people: people))

        var data = BudgetData()
        data.people = people
        data.accounts = [Account(id: "b", name: "Checking", institution: "Bank of America", kind: .checking, balance: 0, owner: .p2)]
        data.transactions = [
            Transaction(id: "p", accountId: "b", date: date(2026, 11, 16), amount: -49_673,
                        payee: "Zelle Transfer to Pamela Ruiz Conf# 8hj2k", categoryId: nil),
            Transaction(id: "r", accountId: "b", date: date(2026, 11, 3), amount: -2_000,
                        payee: "Zelle Transfer to Ronald Tejada Conf# 1aa", categoryId: nil),
            Transaction(id: "m", accountId: "b", date: date(2026, 11, 16), amount: 1_850,
                        payee: "Zelle Transfer from Maria Lopez Conf# 2bb", categoryId: nil),
        ]
        BankSync.markTransfers(&data)
        XCTAssertFalse(data.transactions[0].isTransfer, "Pamela is spending")
        XCTAssertTrue(data.transactions[1].isTransfer, "Ron is your own money")
        XCTAssertFalse(data.transactions[2].isTransfer)
        let s = BudgetStore(data: data, isDemo: true)
        s.calendar = calendar
        XCTAssertEqual(Set(s.toCheck.map(\.id)), ["p", "m"], "both need a category; Maria's $18.50 could be a dinner paid back")
    }

    /// Ron's own example: Marlene is the cell phone, Pamela is child care,
    /// what people send back varies, and the two of you are transfers.
    func testEachPersonIsRememberedOnceAndMoneyBackIsKeptApart() {
        var data = BudgetData()
        data.people = People(p1: "Ron", p2: "Jadira")
        data.accounts = [Account(id: "b", name: "Checking", institution: "Bank of America", kind: .checking, balance: 0, owner: .p2)]
        data.transactions = [
            Transaction(id: "m1", accountId: "b", date: date(2026, 10, 15), amount: -11_500,
                        payee: "Zelle Transfer To Marlene Diaz Conf# 1a", categoryId: nil),
            Transaction(id: "p1", accountId: "b", date: date(2026, 10, 5), amount: -41_744,
                        payee: "Zelle Transfer to Pamela Ruiz Conf# 2b", categoryId: nil),
        ]
        let s = BudgetStore(data: data, isDemo: true)
        s.calendar = calendar
        s.categorize("m1", as: "phone")
        s.categorize("p1", as: "kids")

        func sorted(_ payee: String, _ amount: Cents) -> String? {
            BankSync.categorize(payee: payee, amount: amount, rules: s.data.rules)
        }
        XCTAssertEqual(sorted("Zelle Transfer To Marlene Diaz Conf# 9z", -11_500), "phone", "Marlene next month")
        XCTAssertEqual(sorted("Zelle Transfer to Pamela Ruiz Conf# 8y", -49_673), "kids", "Pamela next time")
        XCTAssertNil(sorted("Zelle Transfer to Jessica Park Conf# 7x", -3_000), "someone new: you choose")
        XCTAssertNil(sorted("Zelle Transfer from Marlene Diaz Conf# 6w", 2_000), "money back isn't the phone bill")
        XCTAssertNotEqual(BudgetStore.payeeKey("Zelle Transfer from Marlene Diaz"), BudgetStore.payeeKey("Zelle Transfer to Marlene Diaz"))
        XCTAssertTrue(BudgetStore.isHouseholdPayment("Zelle Transfer from Jadira Tejada Conf# 5v", people: s.people))
        XCTAssertFalse(BudgetStore.isLearnable("Zelle Transfer"), "no name: nothing to remember")
    }

    func testHouseholdIsAskedOnceAndPeopleCanBeChangedOrForgotten() {
        var data = BudgetData()
        data.people = People(p1: "Ron", p2: "Jadira")
        data.accounts = [Account(id: "b", name: "Checking", institution: "Bank of America", kind: .checking, balance: 0, owner: .p2)]
        data.transactions = [
            Transaction(id: "r", accountId: "b", date: date(2026, 11, 3), amount: -2_000,
                        payee: "Zelle Transfer to Ronda Smith Conf# 1a", categoryId: nil),
            Transaction(id: "m", accountId: "b", date: date(2026, 11, 15), amount: -11_500,
                        payee: "Zelle Transfer To Marlene Diaz Conf# 2b", categoryId: nil),
        ]
        BankSync.markTransfers(&data)
        let s = BudgetStore(data: data, isDemo: true)
        s.calendar = calendar
        s.now = { self.date(2026, 11, 20) }

        // "Ronda" looks like "Ron": a guess, so Budget asks.
        XCTAssertTrue(s.data.transactions[0].isTransfer)
        XCTAssertEqual(s.householdQuestions, ["Ronda Smith"])
        XCTAssertTrue(s.attention().contains(.household(name: "Ronda Smith")))
        s.answerHousehold("Ronda Smith", isUs: false)
        XCTAssertFalse(s.data.transactions[0].isTransfer, "someone you pay")
        XCTAssertTrue(s.toCheck.contains { $0.id == "r" })
        XCTAssertTrue(s.householdQuestions.isEmpty, "asked once")

        // What sorting taught shows in People you pay, and can change.
        s.categorize("m", as: "shopping")
        XCTAssertEqual(s.personRules.map(\.name), ["Marlene Diaz"])
        s.setPersonRule("zelle marlene diaz", to: "phone")
        XCTAssertEqual(s.data.transactions.first { $0.id == "m" }?.categoryId, "phone", "past payment moves too")
        s.forgetPersonRule("zelle marlene diaz")
        XCTAssertTrue(s.personRules.isEmpty)
    }

    /// A bigger 401(k) contribution: the check drops $500. The plan asks
    /// after the first one instead of waiting months for the usual to catch up.
    func testALowerPaycheckIsAskedAboutRightAway() {
        let s = store()
        XCTAssertTrue(s.payChanges().isEmpty, "steady pay: nothing to ask")
        s.data.transactions.append(Transaction(id: "nov", accountId: "r", date: date(2026, 11, 10), amount: 450_000,
                                               payee: "Payroll", categoryId: "income"))
        s.now = { self.date(2026, 11, 20) }
        let change = s.payChanges().first
        XCTAssertEqual(change?.perCheckDrop, 50_000)
        XCTAssertEqual(change?.newMonthly, 450_000)
        XCTAssertEqual(change?.inARow, 1)
        XCTAssertTrue(s.attention().contains(.payChange(sourceId: change!.sourceId)))

        s.acceptPayChange(change!)
        XCTAssertEqual(s.data.priorities?.plannedIncome, 450_000, "the income you typed comes down too")
        XCTAssertEqual(s.monthPlan(s.currentMonth).income, 450_000)
        XCTAssertEqual(s.averageIncome(before: s.month(1, from: s.currentMonth)), 450_000, "not months of catching up")
        XCTAssertTrue(s.payChanges().isEmpty, "asked once")
    }

    func testAOneOffIsLeftAloneUntilItHappensAgain() {
        let s = store()
        s.data.transactions.append(Transaction(id: "nov", accountId: "r", date: date(2026, 11, 10), amount: 450_000,
                                               payee: "Payroll", categoryId: "income"))
        s.now = { self.date(2026, 11, 20) }
        s.dismissPayChange(s.payChanges()[0])
        XCTAssertTrue(s.payChanges().isEmpty)
        XCTAssertEqual(s.data.priorities?.plannedIncome, 500_000, "nothing changed")
        // December's check is lower again: two in a row, so it asks again.
        s.data.transactions.append(Transaction(id: "dec", accountId: "r", date: date(2026, 12, 10), amount: 450_000,
                                               payee: "Payroll", categoryId: "income"))
        s.now = { self.date(2026, 12, 15) }
        XCTAssertEqual(s.payChanges().first?.inARow, 2)
    }
}
