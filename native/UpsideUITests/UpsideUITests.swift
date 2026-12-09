import XCTest

/// End to end: the real app, on the sample budget (`-demo`, nothing saved,
/// no bank or iCloud), driven the way a person would. Each test starts
/// fresh. Screens are found by what they say, so a test also checks wording.
final class UpsideUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ args: String...) {
        app.launchArguments = ["-demo", "-tab", "budget"] + args
        app.launch()
    }

    /// Anything on screen whose label contains `text`.
    private func any(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    private func button(_ prefix: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
    }

    /// Swipes a row left until `action` shows (twice at most: a swipe right
    /// after scrolling can land while the list is still settling).
    private func swipeToReveal(_ action: XCUIElement, on row: XCUIElement) -> Bool {
        // Bring the row up off the bottom, where the floating tab bar sits
        // over it: a tap still reaches it there, a swipe lands on the bar.
        let screen = app.frame
        for _ in 0..<4 where row.exists && row.frame.maxY > screen.minY + screen.height * 0.7 {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
        }
        for _ in 0..<2 {
            row.swipeLeft()
            if action.waitForExistence(timeout: 3) { return true }
        }
        // Say what's on screen, so a failure shows its cause.
        print("SWIPE FAILED on \(row.label) at \(row.frame) in \(screen)\n\(app.debugDescription)")
        return false
    }

    /// Scrolls the current screen until `element` is there (or gives up).
    @discardableResult
    private func scrollTo(_ element: XCUIElement, swipes: Int = 8) -> Bool {
        for _ in 0..<swipes where !(element.exists && element.isHittable) { app.swipeUp() }
        return element.exists
    }

    func testStoppingABillThenRestartingIt() {
        launch("-open", "bills")
        XCTAssertTrue(app.navigationBars["Bills & subscriptions"].waitForExistence(timeout: 10))
        // The bill's row (a button), not a line that mentions Netflix.
        let netflix = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Netflix'")).firstMatch
        XCTAssertTrue(scrollTo(netflix), "Netflix is one of the sample subscriptions")
        let stop = app.buttons["Stop"]
        XCTAssertTrue(swipeToReveal(stop, on: netflix), "Stop is the first swipe action")
        stop.tap()
        // Paid this month: "After this month". Not yet: "It already stopped".
        let choice = [app.buttons["After this month"], app.buttons["It already stopped"]]
        XCTAssertTrue(choice[0].waitForExistence(timeout: 5) || choice[1].exists, "asks when it stops")
        (choice[0].exists ? choice[0] : choice[1]).tap()
        let restart = app.buttons["Restart"]
        XCTAssertTrue(scrollTo(restart), "listed under Stopped")
        restart.tap()
        XCTAssertFalse(restart.waitForExistence(timeout: 2), "back with the other bills")
    }

    func testChoosingWhatGivesThenUndoingIt() {
        launch("-open", "overrun", "-tight")
        XCTAssertTrue(app.navigationBars["Over the plan"].waitForExistence(timeout: 10))
        let cards = button("Pay ")
        XCTAssertTrue(scrollTo(cards), "cards is one of the choices")
        cards.tap()
        let undo = app.buttons["Undo"]
        XCTAssertTrue(scrollTo(undo), "the choice shows, with Undo")
        XCTAssertTrue(any("less on cards this month").exists, "said once, as one line")
        undo.tap()
        XCTAssertTrue(scrollTo(button("Pay ")), "the choices are back")
    }

    func testIncomeOpensFromBudgetAndShowsTheMonth() {
        launch()
        let income = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Income'")).firstMatch
        XCTAssertTrue(scrollTo(income), "Income is on the Budget card")
        income.tap()
        XCTAssertTrue(app.navigationBars["Income"].waitForExistence(timeout: 5))
        XCTAssertTrue(any("in so far in").exists)
        XCTAssertTrue(scrollTo(any("Learn more")))
    }

    func testTripsAreOneCardThatOpensEveryTrip() {
        launch()
        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Trips'")).firstMatch
        XCTAssertTrue(scrollTo(card), "one Trips card on Budget")
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Miami'")).count, 0,
                       "the trip is inside the card, not a card of its own")
        card.tap()
        XCTAssertTrue(app.navigationBars["Trips"].waitForExistence(timeout: 5))
        XCTAssertTrue(any("Miami").exists, "every trip is listed")
        XCTAssertTrue(scrollTo(app.buttons["Add a trip"]))
    }

    func testLearnMoreOpensHowUpsideWorksAtItsTopic() {
        launch("-open", "help:overspending")
        XCTAssertTrue(app.navigationBars["How Upside works"].waitForExistence(timeout: 10))
        let title = app.staticTexts["When you go over"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertTrue(title.isHittable, "the topic's title isn't under the bar")
    }

    func testStoppingABillCanBeUndoneFromTheToast() {
        launch("-open", "bills")
        XCTAssertTrue(app.navigationBars["Bills & subscriptions"].waitForExistence(timeout: 10))
        let netflix = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Netflix'")).firstMatch
        XCTAssertTrue(scrollTo(netflix))
        XCTAssertTrue(swipeToReveal(app.buttons["Stop"], on: netflix))
        app.buttons["Stop"].tap()
        let choice = [app.buttons["After this month"], app.buttons["It already stopped"]]
        XCTAssertTrue(choice[0].waitForExistence(timeout: 5) || choice[1].exists)
        (choice[0].exists ? choice[0] : choice[1]).tap()
        XCTAssertTrue(any("stopped").waitForExistence(timeout: 3), "the toast says what happened")
        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        undo.tap()
        XCTAssertFalse(app.buttons["Restart"].waitForExistence(timeout: 2), "nothing stopped after Undo")
    }

    func testAnIncomeSourceCanBeTakenOutAndPutBack() {
        launch("-open", "income")
        XCTAssertTrue(app.navigationBars["Income"].waitForExistence(timeout: 10))
        let source = any("Payroll Deposit")
        XCTAssertTrue(scrollTo(source))
        source.swipeLeft()
        let notIncome = app.buttons["Not income"]
        XCTAssertTrue(notIncome.waitForExistence(timeout: 5), "Not income is a swipe away")
        notIncome.tap()
        let undo = app.buttons["Undo"]
        XCTAssertTrue(undo.waitForExistence(timeout: 3))
        undo.tap()
        XCTAssertTrue(any("Payroll Deposit").waitForExistence(timeout: 3), "back after Undo")
    }

    func testStartTheMonthShowsThreeStepsAndCloses() {
        launch("-open", "monthstart")
        let bar = app.navigationBars.matching(NSPredicate(format: "identifier BEGINSWITH 'Start '")).firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 10))
        XCTAssertTrue(any("Wrap up").exists)
        XCTAssertTrue(any("Income for").exists)
        XCTAssertTrue(any("Your plan").exists)
        app.buttons["Later"].tap()
        XCTAssertFalse(bar.waitForExistence(timeout: 2))
    }

    func testSavingAndTripsAreOneSection() {
        launch()
        XCTAssertTrue(scrollTo(app.staticTexts["Saving & trips"]), "one section for everything set aside")
        let savings = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Savings'")).firstMatch
        XCTAssertTrue(scrollTo(savings))
        savings.tap()
        XCTAssertTrue(app.navigationBars["Savings"].waitForExistence(timeout: 5))
    }

    func testAdjustLimitOpensFromACategory() {
        launch("-open", "category:groceries")
        let adjust = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Adjust limit' OR label CONTAINS 'Set a limit'")).firstMatch
        XCTAssertTrue(adjust.waitForExistence(timeout: 10))
        adjust.tap()
        XCTAssertTrue(app.navigationBars["Adjust limit"].waitForExistence(timeout: 5))
        app.buttons["Cancel"].tap()
    }

    func testASubscriptionQuestionIsAnsweredInOneTap() {
        launch()
        var question = any("went up")
        if !question.waitForExistence(timeout: 5) {
            let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Show '")).firstMatch
            if scrollTo(more) { more.tap() }
            question = any("went up")
        }
        XCTAssertTrue(scrollTo(question), "Netflix's price increase is asked about")
        question.tap()
        let keep = app.buttons["Keep it"]
        XCTAssertTrue(keep.waitForExistence(timeout: 5))
        keep.tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 3), "and can be undone")
    }

    func testHowUpsideWorksOpensFromSettings() {
        app.launchArguments = ["-demo", "-tab", "settings"]
        app.launch()
        let row = any("How Upside works")
        XCTAssertTrue(scrollTo(row))
        row.tap()
        XCTAssertTrue(app.navigationBars["How Upside works"].waitForExistence(timeout: 5))
    }

    func testTappingABillOpensIt() {
        launch("-open", "bills")
        XCTAssertTrue(app.navigationBars["Bills & subscriptions"].waitForExistence(timeout: 10))
        let netflix = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Netflix'")).firstMatch
        XCTAssertTrue(scrollTo(netflix), "a bill row is a button")
        netflix.tap()
        XCTAssertTrue(app.navigationBars["Netflix"].waitForExistence(timeout: 5), "its own page")
        XCTAssertTrue(any("Charges").exists)
        app.buttons["Done"].tap()
    }

    func testTappingAnIncomeSourceOpensIt() {
        launch("-open", "income")
        XCTAssertTrue(app.navigationBars["Income"].waitForExistence(timeout: 10))
        let source = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Payroll Deposit'")).firstMatch
        XCTAssertTrue(scrollTo(source))
        source.tap()
        XCTAssertTrue(app.navigationBars["Payroll Deposit"].waitForExistence(timeout: 5))
        XCTAssertTrue(scrollTo(app.buttons["Not income"]), "the action is right there, no long-press")
        app.buttons["Done"].tap()
    }

    // MARK: - Newer screens, end to end

    func testTrendsShowsWhereItGoes() {
        launch("-open", "trends")
        let header = any("Where it goes in")
        XCTAssertTrue(scrollTo(header), "last month as shares of take-home")
        XCTAssertTrue(scrollTo(any("Needs")), "needs, wants and saved")
        XCTAssertTrue(scrollTo(any("Food eaten out")), "food out against groceries")
    }

    func testACategoryCanCountAsANeedOrAWant() {
        launch("-open", "category:dining")
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Counts as'")).firstMatch
        XCTAssertTrue(scrollTo(picker), "Need / Want on the category page")
        let shown = { "\(picker.label) \(picker.value as? String ?? "")" }
        XCTAssertTrue(shown().contains("Want"), "dining starts as a want: \(shown())")
        picker.tap()
        let need = app.buttons["Need"]
        XCTAssertTrue(need.waitForExistence(timeout: 5))
        need.tap()
        let deadline = Date().addingTimeInterval(5)
        while !shown().contains("Need") && Date() < deadline { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
        XCTAssertTrue(shown().contains("Need"), "and it sticks: \(shown())")
    }

    func testPlanShowsYourLimitsWithoutTheOldClutter() {
        launch("-open", "priorities")
        XCTAssertTrue(app.navigationBars["Plan"].waitForExistence(timeout: 10))
        XCTAssertTrue(scrollTo(any("Groceries")), "limits are listed")
        XCTAssertFalse(any("Start from what you usually spend").exists)
        XCTAssertFalse(any("a big cut").exists)
        XCTAssertFalse(any("Step down to it instead").exists)
        app.buttons["Cancel"].tap()
    }

    func testWrapUpShowsItsMath() {
        launch("-open", "checkin")
        // A leftover is simply saved now, so there may be nothing to decide.
        let later = app.buttons["Later"], done = app.buttons["Done"]
        XCTAssertTrue(later.waitForExistence(timeout: 10) || done.exists, "Wrap up opens")
        if later.exists {
            XCTAssertTrue(any("went over").exists || any("didn’t go").exists || any("in a row").exists
                          || any("paid for").exists, "a wrap-up step")
            XCTAssertFalse(any("left over from").exists, "a leftover isn't asked about")
            later.tap()
        } else {
            done.tap()
        }
    }

    func testAPurchaseCanBeMarkedABillWithATap() {
        launch("-open", "purchase:dining")
        let menu = app.buttons.matching(NSPredicate(format: "label CONTAINS 'a bill or subscription'")).firstMatch
        XCTAssertTrue(scrollTo(menu), "It's a bill or subscription is on the purchase page")
        menu.tap()
        XCTAssertTrue(app.buttons["Utilities"].waitForExistence(timeout: 5), "pick a Bills category")
    }

    // MARK: - Every screen opens

    /// Every screen Upside can show opens on the sample budget, draws, and
    /// leaves the app running: a smoke test so a screen no other test visits
    /// can't quietly break.
    func testEveryScreenOpens() {
        let screens: [[String]] = [
            ["-tab", "budget"], ["-tab", "accounts"], ["-tab", "transactions"], ["-tab", "settings"],
            ["-tab", "budget", "-open", "category:groceries"], ["-tab", "budget", "-open", "review"],
            ["-tab", "budget", "-open", "trip:miami"], ["-tab", "budget", "-open", "bills"],
            ["-tab", "budget", "-open", "monthstart"], ["-tab", "budget", "-open", "income"],
            ["-tab", "budget", "-open", "trips"], ["-tab", "budget", "-open", "cards"],
            ["-tab", "budget", "-open", "trends"], ["-tab", "budget", "-open", "help:overspending"],
            ["-tab", "budget", "-open", "year"], ["-tab", "budget", "-open", "business"],
            ["-tab", "budget", "-open", "cashflow"],
            ["-tab", "budget", "-open", "search:amazon"], ["-tab", "budget", "-open", "limits"],
            ["-tab", "budget", "-open", "priorities"], ["-tab", "budget", "-open", "overrun", "-tight"],
            ["-tab", "budget", "-open", "savings"], ["-tab", "budget", "-open", "checkin"],
            ["-tab", "budget", "-open", "bank"], ["-tab", "budget", "-open", "extra"],
            ["-tab", "budget", "-open", "recap"], ["-tab", "budget", "-open", "purchase:dining"],
            ["-tab", "accounts", "-open", "account:ron-card"], ["-tab", "accounts", "-open", "reorder"],
            ["-tab", "budget", "-largestText"], ["-tab", "budget", "-open", "priorities", "-largestText"],
        ]
        for args in screens {
            app.launchArguments = ["-demo"] + args
            app.launch()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "\(args) opens")
            let drew = app.staticTexts.firstMatch.waitForExistence(timeout: 10)
            XCTAssertTrue(drew, "\(args) draws")
            sleep(1)
            XCTAssertEqual(app.state, .runningForeground, "\(args) still running")
            app.terminate()
        }
    }

    /// Screens reached only by tapping: People you pay (Settings) and adding
    /// a goal (Budget).
    func testScreensReachedByTappingOpen() {
        app.launchArguments = ["-demo", "-tab", "settings"]
        app.launch()
        let people = any("People you pay")
        XCTAssertTrue(scrollTo(people))
        people.tap()
        XCTAssertTrue(app.navigationBars["People you pay"].waitForExistence(timeout: 5))
        app.terminate()

        launch()
        let add = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add a goal'")).firstMatch
        XCTAssertTrue(scrollTo(add), "Add a goal or trip on Budget")
        add.tap()
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 5), "the goal editor draws")
    }
}
