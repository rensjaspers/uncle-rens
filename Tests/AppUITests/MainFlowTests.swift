import XCTest

final class MainFlowTests: XCTestCase {
    private static let largeText = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"]

    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTurnsOnAndPausesProtection() {
        let app = launch(language: "en")
        capture(app, "01-onboarding")
        turnOnProtection(in: app)
        capture(app, "02-protection-on")
        app.buttons["Pause"].tap()
        app.buttons["5 minutes"].tap()
        XCTAssertTrue(app.buttons["Resume protection"].waitForExistence(timeout: 10))
        capture(app, "03-paused")
        app.buttons["Resume protection"].tap()
    }

    @MainActor
    func testShowsDownloadedList() {
        let app = launch(language: "en")
        turnOnProtection(in: app)
        app.tabBars.buttons["Activity"].tap()
        capture(app, "04-activity")
        app.tabBars.buttons["Settings"].tap()
        capture(app, "05-settings")
        app.tabBars.buttons["Blocking"].tap()
        app.swipeUp()
        app.staticTexts["Filter lists"].tap()
        openDownloadedList(in: app)
    }

    @MainActor
    func testKeepsListsStillDuringFirstUpdate() { checkFirstUpdate(in: launch(language: "nl")) }

    @MainActor
    func testKeepsListsStillWithLargeText() { checkFirstUpdate(in: launch(language: "nl", extraArguments: Self.largeText)) }

    @MainActor
    private func checkFirstUpdate(in app: XCUIApplication) {
        openDutchFilterLists(in: app)
        let list = app.staticTexts["HaGeZi Multi Normal"]
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        let frame = list.frame
        app.buttons["Werk nu bij"].tap()
        waitForText("laatst gecontroleerd", in: app)
        XCTAssertEqual(list.frame, frame)
    }

    @MainActor
    private func openDutchFilterLists(in app: XCUIApplication) {
        app.buttons["Niet nu"].tap()
        app.tabBars.buttons["Blokkeren"].tap()
        let link = app.staticTexts["Filterlijsten"]
        for _ in 0..<12 where !link.isHittable { app.swipeUp() }
        link.tap()
    }

    @MainActor
    func testExplainsPrivateRelay() {
        let app = launch(language: "nl")
        capture(app, "24-dutch-onboarding")
        openDutchPrivacySettings(in: app)
        let relay = app.switches["Sta iCloud-privédoorgifte toe"]
        XCTAssertTrue(relay.waitForExistence(timeout: 10))
        capture(app, "25-dutch-privacy")
        relay.switches.firstMatch.tap()
        waitForText("Je staat privédoorgifte toe", in: app)
        capture(app, "26-dutch-privacy-relay-allowed")
    }

    @MainActor
    private func openDutchPrivacySettings(in app: XCUIApplication) {
        app.buttons["Niet nu"].tap()
        app.tabBars.buttons["Instellingen"].tap()
        app.staticTexts["Privacy"].tap()
    }

    @MainActor
    func testChecksBlockingInDiagnostics() {
        let app = launch(language: "nl")
        app.buttons["Zet bescherming aan"].tap()
        waitForText("Nu geblokkeerd", in: app)
        XCTAssertFalse(app.buttons["Test of het werkt"].exists)
        app.tabBars.buttons["Instellingen"].tap()
        openDiagnostics(in: app)
        let button = app.buttons["Test of het werkt"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        checkBlocking(with: button, in: app)
    }

    @MainActor
    private func openDiagnostics(in app: XCUIApplication) {
        let link = app.staticTexts["Diagnose"]
        for _ in 0..<5 where !link.isHittable { app.swipeUp() }
        link.tap()
    }

    @MainActor
    private func checkBlocking(with button: XCUIElement, in app: XCUIApplication) {
        let frame = button.frame
        button.tap()
        waitForText("Het testadres is geblokkeerd", in: app)
        XCTAssertEqual(button.frame, frame)
        capture(app, "27-dutch-diagnostics")
    }

    @MainActor
    func testShowsPrivacyPolicy() {
        let app = launch(language: "nl")
        app.buttons["Niet nu"].tap()
        app.tabBars.buttons["Instellingen"].tap()
        app.staticTexts["Privacybeleid"].tap()
        waitForText("Deze app verzamelt geen gegevens over jou", in: app)
        capture(app, "28-dutch-privacy-policy")
    }

    @MainActor
    func testChoosesCategoriesInDutch() {
        let app = launch(language: "nl")
        openCategories(in: app)
        switchCategory("socialMedia", in: app)
        app.tabBars.buttons["Bescherming"].tap()
        waitForText("Sociale media, Nu geblokkeerd", in: app)
        capture(app, "19-dutch-protection-on")
        app.swipeDown()
        openLimits(in: app)
    }

    @MainActor
    func testKeepsLayoutStillWhenPressingButtons() {
        let app = launch(language: "nl")
        app.buttons["Niet nu"].tap()
        let anchors = [app.staticTexts["Jouw blokkeerkeuzes"], app.buttons["Kies wat je blokkeert"]]
        XCTAssertTrue(anchors[0].waitForExistence(timeout: 10))
        let frames = anchors.map(\.frame)
        app.buttons["Zet bescherming aan"].tap()
        XCTAssertEqual(anchors.map(\.frame), frames)
        waitForText("Nu geblokkeerd", in: app)
        XCTAssertEqual(anchors.map(\.frame), frames)
        pauseInDutch(app)
        XCTAssertEqual(anchors.map(\.frame), frames)
        checkCategoriesStayInPlace(in: app)
    }

    @MainActor
    private func openCategories(in app: XCUIApplication) {
        app.buttons["Zet bescherming aan"].tap()
        waitForText("Nu geblokkeerd", in: app)
        app.buttons["Kies wat je blokkeert"].tap()
        capture(app, "18-dutch-categories")
    }

    @MainActor
    private func pauseInDutch(_ app: XCUIApplication) {
        app.buttons["Pauzeer"].tap()
        XCTAssertTrue(app.buttons["5 minuten"].waitForExistence(timeout: 10))
        app.buttons["5 minuten"].tap()
        waitForText("Nu niet geblokkeerd", in: app)
    }

    @MainActor
    private func checkCategoriesStayInPlace(in app: XCUIApplication) {
        app.tabBars.buttons["Blokkeren"].tap()
        let anchors = [app.switches["category-adsAndTrackers"], app.switches["category-harmfulSites"], app.switches["category-socialMedia"]]
        XCTAssertTrue(anchors[2].waitForExistence(timeout: 10))
        let frames = anchors.map(\.frame)
        app.buttons["Hervat bescherming"].tap()
        XCTAssertTrue(app.buttons["Pauzeer"].waitForExistence(timeout: 10))
        XCTAssertEqual(anchors.map(\.frame), frames)
        switchCategory("harmfulSites", in: app)
        XCTAssertEqual(anchors.map(\.frame), frames)
    }

    @MainActor
    func testReportsNothingSelected() {
        let app = launch(language: "nl")
        app.buttons["Niet nu"].tap()
        app.buttons["Kies wat je blokkeert"].tap()
        switchCategory("adsAndTrackers", in: app)
        app.buttons["Zet bescherming aan"].tap()
        app.tabBars.buttons["Bescherming"].tap()
        waitForText("Je hebt niets gekozen om te blokkeren", in: app)
        XCTAssertTrue(app.buttons["Zet uit"].waitForExistence(timeout: 30))
        capture(app, "21-dutch-nothing-selected")
    }

    @MainActor
    private func switchCategory(_ name: String, in app: XCUIApplication) {
        let category = app.switches["category-\(name)"]
        XCTAssertTrue(category.waitForExistence(timeout: 10))
        category.switches.firstMatch.tap()
    }

    @MainActor
    private func openLimits(in app: XCUIApplication) {
        app.swipeUp()
        app.staticTexts["Wat deze app wel en niet doet"].tap()
        XCTAssertTrue(app.staticTexts["Zo werkt het"].waitForExistence(timeout: 10))
        capture(app, "20-dutch-limits")
    }

    @MainActor
    func testSkipsOnboardingInDutch() {
        let app = launch(language: "nl")
        app.buttons["Niet nu"].tap()
        XCTAssertTrue(app.buttons["protection-on-button"].waitForExistence(timeout: 10))
        capture(app, "08-dutch-off")
    }

    @MainActor
    func testStaysUsableWithLargeText() {
        let app = launch(language: "nl", extraArguments: Self.largeText)
        skipLargeOnboarding(in: app)
        XCTAssertTrue(app.buttons["protection-on-button"].waitForExistence(timeout: 10))
        capture(app, "11-large-text-off")
        app.tabBars.buttons["Blokkeren"].tap()
        capture(app, "23-large-text-categories")
        app.tabBars.buttons["Instellingen"].tap()
        capture(app, "12-large-text-settings")
        app.staticTexts["DNS-server"].tap()
        capture(app, "13-large-text-dns-server")
    }

    @MainActor
    private func skipLargeOnboarding(in app: XCUIApplication) {
        capture(app, "10-large-text-onboarding")
        capture(app, "17-large-text-onboarding-actions")
        app.buttons["Niet nu"].tap()
    }

    @MainActor
    func testShowsDarkMode() throws {
        try XCTSkipUnless(UITraitCollection.current.userInterfaceStyle == .dark, "The simulator uses light mode.")
        let app = launch(language: "nl")
        app.buttons["Niet nu"].tap()
        XCTAssertTrue(app.buttons["protection-on-button"].waitForExistence(timeout: 10))
        capture(app, "14-dark-off")
        app.tabBars.buttons["Blokkeren"].tap()
        capture(app, "22-dark-categories")
        app.tabBars.buttons["Instellingen"].tap()
        capture(app, "15-dark-settings")
    }

    @MainActor
    func testPassesAccessibilityAudit() throws {
        let app = launch(language: "en")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait])
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.buttons["protection-on-button"].waitForExistence(timeout: 10))
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .trait])
    }

    @MainActor
    private func turnOnProtection(in app: XCUIApplication) {
        app.buttons["Turn on protection"].tap()
        waitForText("Blocked now", in: app)
    }

    @MainActor
    private func waitForText(_ text: String, in app: XCUIApplication) {
        let element = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 90), text)
    }

    @MainActor
    private func openDownloadedList(in app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["HaGeZi Multi Normal"].waitForExistence(timeout: 10))
        capture(app, "06-filter-lists")
        app.staticTexts["HaGeZi Multi Normal"].tap()
        capture(app, "07-filter-list-detail")
    }

    @MainActor
    private func launch(language: String, extraArguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-previewTunnel", "-resetStorage", "-AppleLanguages", "(\(language))"]
        app.launchArguments += extraArguments
        app.launch()
        return app
    }

    @MainActor
    private func capture(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
