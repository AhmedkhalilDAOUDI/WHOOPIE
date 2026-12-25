import XCTest

/// Sideways swipes share the screen with buttons, vertical scrolling and charts. These drive the real app on
/// made-up data in a throwaway store, because only real touches show which of them wins.
final class SwipeUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = launch()
    }

    // MARK: - Tabs

    func testSwipeAcrossACardChangesTabWithoutOpeningIt() {
        // Each start is a card or row that opens a page when tapped.
        for (tab, card, next) in [("Train", "Workout history", "Trends"), ("Trends", "Recovery", "Health"),
                                  ("Health", "Stress monitor", "More")] {
            openTab(tab)
            swipe(from: hittable(card), dx: -220)
            XCTAssertTrue(tabButton(next).wait(for: \.isSelected, toEqual: true, timeout: 5),
                          "\(tab): the swipe did not reach \(next)")
            // The card opens on the tab that was left, so go back and look.
            openTab(tab)
            assertAtRoot("\(tab): swiping across \(card) opened it")
        }
        openTab("More")
        swipe(from: hittable("Breathe"), dx: 220)
        XCTAssertTrue(tabButton("Health").wait(for: \.isSelected, toEqual: true, timeout: 5))
        openTab("More")
        assertAtRoot("More: swiping across Breathe opened it")
    }

    func testSwipeOnTodayOpensNothing() {
        for (row, dx) in [("Sleep", 220.0), ("Workouts", -220.0), ("Healthspan", 220.0), ("Journal", -220.0)] {
            swipe(from: myDayRow(row), dx: dx)
            XCTAssertFalse(backButton.waitForExistence(timeout: 2), "swiping across \(row) opened it")
            XCTAssertFalse(app.buttons["Done"].exists, "swiping across \(row) opened a sheet")
            XCTAssertTrue(tabButton("Today").isSelected)
        }
    }

    func testTapOpensACardAndRightSwipeGoesBack() {
        openTab("Trends")
        hittable("Recovery").tap()
        XCTAssertTrue(backButton.waitForExistence(timeout: 5), "tapping Recovery did not open it")

        // A tab swipe must not reach through an opened page.
        swipeMidScreen(dx: -220)
        XCTAssertTrue(backButton.waitForExistence(timeout: 2))
        XCTAssertTrue(tabButton("Trends").isSelected, "a swipe on an opened page changed tab")

        // From the edge, which goes back on every supported iOS version.
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: edge.withOffset(CGVector(dx: 300, dy: 0)))
        XCTAssertTrue(backButton.waitForNonExistence(timeout: 5), "the edge swipe did not go back")
        XCTAssertTrue(tabButton("Trends").isSelected, "going back changed tab")
    }

    func testVerticalDragOnACardScrollsWithoutOpeningIt() {
        openTab("Trends")
        let card = hittable("Recovery")
        let before = card.frame.minY
        drag(from: card, dx: 0, dy: -200)
        XCTAssertLessThan(card.frame.minY, before - 50, "the page did not scroll")
        XCTAssertTrue(tabButton("Trends").isSelected)
        assertAtRoot("scrolling opened the card")
    }

    // MARK: - Heart rate charts

    func testClassicHeartRateChartKeepsItsGestures() {
        openDashboard("Classic Today")
        swipeMidScreen(dx: 220)
        XCTAssertTrue(day("Yesterday").waitForExistence(timeout: 5), "the swipe did not change the day")

        let chart = app.descendants(matching: .any)["Heart rate, 24 hours"].firstMatch
        scroll(to: chart)
        chart.pinch(withScale: 3, velocity: 2)
        let reset = app.buttons["Reset"].firstMatch
        XCTAssertTrue(reset.waitForExistence(timeout: 5), "pinching the chart did not zoom it")

        swipe(from: chart, dx: 160)
        XCTAssertTrue(reset.exists, "dragging the zoomed chart reset it")
        scrollToTop()
        XCTAssertTrue(day("Yesterday").waitForExistence(timeout: 5), "dragging the chart changed the day")
    }

    func testLiquidHeartRateCardTellsSwipeHoldAndTapApart() {
        openDashboard("Liquid Today")
        let card = app.buttons.containing(NSPredicate(format: "label CONTAINS 'Min' AND label CONTAINS 'Max'")).firstMatch
        scroll(to: card)

        // Holding first reads the chart: same day, nothing opened.
        let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.6))
        start.press(forDuration: 0.6, thenDragTo: start.withOffset(CGVector(dx: 160, dy: 0)))
        XCTAssertTrue(card.waitForExistence(timeout: 2), "reading the chart opened the timeline")
        scrollToTop()
        XCTAssertTrue(day("Today").waitForExistence(timeout: 5), "reading the chart changed the day")

        // A quick swipe across the same card changes the day.
        scroll(to: card)
        swipe(from: card, dx: 220)
        scrollToTop()
        XCTAssertTrue(day("Yesterday").waitForExistence(timeout: 5), "the swipe did not change the day")

        // The title, because the chart line itself takes the touch and does not open the timeline.
        scroll(to: card)
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.12)).tap()
        XCTAssertTrue(card.waitForNonExistence(timeout: 5), "tapping the card did not open the timeline")
    }

    // MARK: - Language

    /// English is the only language built, so a French phone must still get English.
    func testFrenchPhoneStillGetsEnglish() {
        app.terminate()
        app = launch(["-AppleLanguages", "(fr-FR)", "-AppleLocale", "fr_FR"])
        for (tab, title) in [("Today", "My day"), ("Train", "Recent workouts"), ("Trends", "Last 7 days"),
                             ("Health", "Age history"), ("More", "Appearance")] {
            openTab(tab)
            XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 5), "\(tab) is missing \(title)")
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = "French phone, \(tab)"
            shot.lifetime = .keepAlways
            add(shot)
        }
    }

    // MARK: - Helpers

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--demo-seed", "--ui-testing"] + extra
        app.launch()
        XCTAssertTrue(app.staticTexts["My day"].waitForExistence(timeout: 60), "Today did not appear")
        // The made-up days are written after launch.
        let age = app.buttons.matching(NSPredicate(format: "label MATCHES 'Healthspan.*[0-9]'")).firstMatch
        XCTAssertTrue(age.waitForExistence(timeout: 60), "the made-up data did not load")
        return app
    }

    private var backButton: XCUIElement { app.navigationBars.buttons.firstMatch }

    private func tabButton(_ name: String) -> XCUIElement { app.tabBars.buttons[name] }

    private func openTab(_ name: String) {
        tabButton(name).tap()
        XCTAssertTrue(tabButton(name).wait(for: \.isSelected, toEqual: true, timeout: 5))
    }

    private func openDashboard(_ name: String) {
        let item = app.buttons[name]
        // Soon after launch the menu can miss its first tap.
        for attempt in 1...3 where !item.exists {
            if attempt > 1 { NSLog("profile menu: tap \(attempt)") }
            app.buttons["Profile and dashboards"].tap()
            _ = item.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(item.exists, "the profile menu did not open")
        item.tap()
        XCTAssertTrue(day("Today").waitForExistence(timeout: 20))
    }

    private func day(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS 'change day'", name)).firstMatch
    }

    private func assertAtRoot(_ message: String) {
        XCTAssertFalse(backButton.waitForExistence(timeout: 2), message)
    }

    private func myDayRow(_ name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).allElementsBoundByIndex.last!
    }

    /// The card or row holding this text, scrolled into reach.
    private func hittable(_ text: String) -> XCUIElement {
        let element = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(text) is missing")
        scroll(to: element)
        return element
    }

    /// Clear of the tab bar, which floats over the content.
    private func scroll(to element: XCUIElement) {
        let window = app.windows.firstMatch.frame
        for _ in 0..<25 {
            if element.exists, element.frame.midY > 140, element.frame.midY < window.maxY - 200 { return }
            let up = element.exists && element.frame.midY <= 140
            dragMargin(dy: up ? 250 : -250)
        }
        XCTFail("could not scroll to \(element)")
    }

    private func scrollToTop() {
        for _ in 0..<25 where !(day("Today").isHittable || day("Yesterday").isHittable) { dragMargin(dy: 400) }
    }

    /// Down the page margin, beside the cards, so that scrolling never holds or presses one.
    private func dragMargin(dy: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: dy < 0 ? 0.7 : 0.3))
        // Resting before the lift leaves no momentum to swallow the next touch.
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: dy)),
                    withVelocity: .default, thenHoldForDuration: 0.3)
    }

    private func swipeMidScreen(dx: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: dx < 0 ? 0.85 : 0.2, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)),
                    withVelocity: .fast, thenHoldForDuration: 0)
    }

    private func swipe(from element: XCUIElement, dx: CGFloat) { drag(from: element, dx: dx, dy: 0) }

    private func drag(from element: XCUIElement, dx: CGFloat, dy: CGFloat) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: dx < 0 ? 0.85 : 0.2, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: dx, dy: dy)),
                    withVelocity: .fast, thenHoldForDuration: 0)
    }
}
