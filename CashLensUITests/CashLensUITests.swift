//
//  CashLensUITests.swift
//  CashLensUITests
//
//  Created by Rushiraj Jadeja on 10/03/25.
//

import UIKit
import XCTest

final class CashLensUITests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.

        // In UI tests it is usually best to stop immediately when a failure occurs.
        continueAfterFailure = false

        // In UI tests it’s important to set the initial state - such as interface orientation - required for your tests before they run. The setUp method is a good place to do this.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    @MainActor
    func testExample() throws {
        // UI tests must launch the application that they test.
        let app = XCUIApplication()
        app.launch()

        // Use XCTAssert and related functions to verify your tests produce the correct results.
    }

    /// Free users never see a budget on Today, so the onboarding
    /// capability preview must not promise a $2,000 budget or an
    /// On Track verdict.
    @MainActor
    func testOnboardingCapabilityPreviewShowsFreeMonthSpend() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "NO",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES"
        ]
        app.launch()

        let continueButton = app.buttons["Continue"].firstMatch
        XCTAssertTrue(continueButton.waitForExistence(timeout: 12), "Onboarding did not appear")
        continueButton.tap() // Welcome → Privacy
        XCTAssertTrue(continueButton.waitForExistence(timeout: 4))
        continueButton.tap() // Privacy → Capability

        let preview = app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", "spent this month")).firstMatch
        XCTAssertTrue(preview.waitForExistence(timeout: 6), "Capability preview did not show the free month-spend line")
        // Scope these checks to the preview. Onboarding sits above Today,
        // and a store that already has a budget can still expose "ON TRACK"
        // from the screen underneath.
        let previewLabel = preview.label
        XCTAssertFalse(previewLabel.localizedCaseInsensitiveContains("ON TRACK"), "Capability preview still shows a budget verdict")
        XCTAssertFalse(previewLabel.localizedCaseInsensitiveContains("budget"), "Capability preview still mentions a budget")
        let capabilityCopy = app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] %@", "patterns you can plan around")).firstMatch
        XCTAssertTrue(capabilityCopy.waitForExistence(timeout: 4), "Capability page copy did not appear")
        XCTAssertFalse(capabilityCopy.label.localizedCaseInsensitiveContains("daily verdict"), "Capability page still promises a daily verdict the free Today screen does not show")
        XCTAssertFalse(capabilityCopy.label.localizedCaseInsensitiveContains("budget"), "Capability page still mentions a budget")
    }

    /// On a short phone the decimal pad covers the optional title.
    /// Focusing the amount must bring the title above Save Expense
    /// without scrolling the amount field off the top.
    @MainActor
    func testOnboardingFirstExpenseKeepsAmountAndTitleVisible() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "NO",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES"
        ]
        app.launch()

        let continueButton = app.buttons["Continue"].firstMatch
        XCTAssertTrue(continueButton.waitForExistence(timeout: 12), "Onboarding did not appear")
        continueButton.tap() // Welcome → Privacy
        XCTAssertTrue(continueButton.waitForExistence(timeout: 4))
        continueButton.tap() // Privacy → Capability
        XCTAssertTrue(continueButton.waitForExistence(timeout: 4))
        continueButton.tap() // Capability → First expense

        let amountField = app.textFields["0"].firstMatch
        XCTAssertTrue(amountField.waitForExistence(timeout: 6), "Onboarding amount field missing")
        // The page focuses the amount on appear, which raises the pad.
        if !app.keyboards.firstMatch.waitForExistence(timeout: 3) {
            amountField.tap()
        }
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4), "Amount field did not take the decimal pad")

        // Give the short-phone scroll a moment to settle.
        let titleField = app.textFields["e.g. Coffee"].firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 4), "Onboarding title field missing")
        XCTAssertTrue(amountField.isHittable, "Amount field scrolled off screen when the keyboard appeared")
        XCTAssertTrue(titleField.isHittable, "Title field stayed hidden behind the keyboard or Save Expense")
    }

    /// Today recomputes its month total from the expenses publisher.
    /// The first save must update that total immediately — not leave
    /// the screen at $0 until the next launch or the next save.
    @MainActor
    func testTodayTotalsUpdateAfterFirstExpense() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES"
        ]
        app.launch()

        // This check is about the empty-to-first-expense transition.
        // A store that already has rows cannot prove that path.
        let firstExpense = app.buttons["Log your first expense"].firstMatch
        guard firstExpense.waitForExistence(timeout: 12) else {
            throw XCTSkip("Today already has expenses; first-save refresh needs an empty store")
        }
        firstExpense.tap()

        XCTAssertTrue(app.staticTexts["Add New"].firstMatch.waitForExistence(timeout: 6), "Add Expense sheet did not appear")

        let amountField = app.textFields.firstMatch
        XCTAssertTrue(amountField.waitForExistence(timeout: 5), "Amount field missing")
        amountField.tap()
        amountField.typeText("12.50")

        let titleField = app.textFields["What was it for?"].firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 4), "Title field missing")
        titleField.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 3), "Title field did not take keyboard focus")
        titleField.typeText("Today refresh")

        let save = app.buttons["Add Expense"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 4), "Save button missing")
        save.tap()

        let savedTitle = app.staticTexts["Today refresh"].firstMatch
        XCTAssertTrue(savedTitle.waitForExistence(timeout: 6), "Saved expense did not appear on Today")

        // Recent can show the new row while the month and summary cards
        // still read the previous empty snapshot. "1 expense" comes only
        // from that recomputed summary, so it proves Today caught up.
        let oneExpense = app.staticTexts["1 expense"].firstMatch
        XCTAssertTrue(oneExpense.waitForExistence(timeout: 4), "Today totals did not update after the first expense")
        XCTAssertFalse(
            app.staticTexts["0 expenses"].firstMatch.exists,
            "Today still says 0 expenses after the first save"
        )
    }

    /// On iPad the floating decimal pad dismisses on the first tap
    /// outside it. That tap must still focus the title field, so the
    /// user can type the title without tapping twice.
    @MainActor
    func testTitleFieldFocusesOnFirstTapAfterAmount() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES"
        ]
        app.launch()

        let firstExpense = app.buttons["Log your first expense"].firstMatch
        if firstExpense.waitForExistence(timeout: 4) {
            firstExpense.tap()
        } else {
            let add = app.buttons["Add expense"].firstMatch
            XCTAssertTrue(add.waitForExistence(timeout: 8), "Add expense control missing")
            add.tap()
        }

        XCTAssertTrue(app.staticTexts["Add New"].firstMatch.waitForExistence(timeout: 6), "Add Expense sheet did not appear")

        let amountField = app.textFields.firstMatch
        XCTAssertTrue(amountField.waitForExistence(timeout: 5), "Amount field missing")
        amountField.tap()
        amountField.typeText("9.50")

        let titleField = app.textFields["What was it for?"].firstMatch
        XCTAssertTrue(titleField.waitForExistence(timeout: 4), "Title field missing")
        titleField.tap()

        // The title field autocapitalizes, so the letter keyboard can
        // expose the key as "q" or "Q". Either one means the text
        // keyboard replaced the decimal pad.
        let letterKey = app.keys["q"].firstMatch
        let shiftedKey = app.keys["Q"].firstMatch
        let textKeyboard = letterKey.waitForExistence(timeout: 3) || shiftedKey.exists
        XCTAssertTrue(textKeyboard, "First tap on the title field did not bring up the text keyboard")
        if let existing = titleField.value as? String,
           !existing.isEmpty,
           existing != "What was it for?" {
            titleField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: existing.count))
        }
        titleField.typeText("One tap title")
        XCTAssertEqual(titleField.value as? String, "One tap title", "Title field did not accept typing after the first tap")
    }

    /// The paywall close button must stay on screen after the feature
    /// list is scrolled. It used to live inside the scroll content, so
    /// one swipe carried it off the top of a short phone.
    @MainActor
    func testPaywallCloseStaysReachableAfterScrolling() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES"
        ]
        app.launch()

        let you = app.tabBars.buttons["You"]
        XCTAssertTrue(you.waitForExistence(timeout: 12), "Tab shell did not appear")
        you.tap()

        let upgrade = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "Upgrade to Pro"))
            .firstMatch
        XCTAssertTrue(upgrade.waitForExistence(timeout: 6), "Upgrade to Pro entry missing")
        upgrade.tap()

        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 8), "Paywall close button missing")
        XCTAssertTrue(close.isHittable, "Paywall close button was not hittable before scrolling")

        app.swipeUp()
        app.swipeUp()

        XCTAssertTrue(close.waitForExistence(timeout: 2), "Paywall close button disappeared after scrolling")
        XCTAssertTrue(close.isHittable, "Paywall close button scrolled off screen")
        close.tap()
        XCTAssertTrue(you.waitForExistence(timeout: 4), "Closing the paywall did not return to You")
    }

    /// Short phones used to hide the subscription category names
    /// behind the save button. The first category label must be
    /// on screen without scrolling.
    @MainActor
    func testAddSubscriptionShowsCategoryNames() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES"
        ]
        app.launch()

        let you = app.tabBars.buttons["You"]
        XCTAssertTrue(you.waitForExistence(timeout: 12), "Tab shell did not appear")
        you.tap()

        let subscriptions = app.staticTexts["Subscriptions"].firstMatch
        var attempts = 0
        while !subscriptions.isHittable && attempts < 8 {
            app.swipeUp()
            attempts += 1
        }
        XCTAssertTrue(subscriptions.waitForExistence(timeout: 4), "Subscriptions row missing")
        subscriptions.tap()

        let add = app.buttons["Add subscription"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 6), "Add subscription button missing")
        add.tap()

        // The amount field can raise the decimal pad on appear, which
        // covers the category row. Dismiss it before checking that the
        // names themselves sit above the save button.
        if app.keyboards.firstMatch.waitForExistence(timeout: 2) {
            app.swipeDown()
        }
        let groceries = app.staticTexts["Groceries"].firstMatch
        XCTAssertTrue(groceries.waitForExistence(timeout: 6), "Subscription category name missing")
        XCTAssertTrue(groceries.isHittable, "Subscription category name stayed hidden behind the save button")

        let startDate = app.staticTexts["START DATE"].firstMatch
        XCTAssertTrue(startDate.waitForExistence(timeout: 4), "Start date label missing")
        XCTAssertTrue(startDate.isHittable, "Start date stayed hidden behind the save button")

        let pickDate = app.buttons["Pick a date"].firstMatch
        XCTAssertTrue(pickDate.waitForExistence(timeout: 4), "Pick a date chip missing")
        XCTAssertTrue(pickDate.isHittable, "Start date chips stayed clipped by the save button")
    }

    /// Onboarding's first-expense categories wrap on a narrow phone
    /// so Transportation is fully visible without a sideways swipe.
    @MainActor
    func testOnboardingShowsTransportationCategory() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "NO",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES"
        ]
        app.launch()

        let continueButton = app.buttons["Continue"].firstMatch
        XCTAssertTrue(continueButton.waitForExistence(timeout: 12), "Onboarding did not appear")
        continueButton.tap()
        XCTAssertTrue(continueButton.waitForExistence(timeout: 4))
        continueButton.tap()
        XCTAssertTrue(continueButton.waitForExistence(timeout: 4))
        continueButton.tap()

        let transportation = app.buttons["Transportation"].firstMatch
        XCTAssertTrue(transportation.waitForExistence(timeout: 6), "Transportation category missing")
        XCTAssertTrue(transportation.isHittable, "Transportation category was clipped off the onboarding form")
    }

    /// At the largest text size, Activity must show the full search
    /// label and the Subscriptions filter without clipping.
    @MainActor
    func testActivitySearchAndSubscriptionsStayReadableAtLargeText() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()

        let activity = app.tabBars.buttons["Activity"]
        XCTAssertTrue(activity.waitForExistence(timeout: 12), "Tab shell did not appear")
        activity.tap()

        let search = app.buttons["Search expenses"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 6), "Search expenses control missing")
        XCTAssertTrue(app.staticTexts["Search expenses"].firstMatch.waitForExistence(timeout: 2), "Search label was truncated")

        let subscriptions = app.buttons["Subscriptions"].firstMatch
        XCTAssertTrue(subscriptions.waitForExistence(timeout: 4), "Subscriptions filter missing")
        XCTAssertTrue(subscriptions.isHittable, "Subscriptions filter was clipped off screen")

        // The filter header used to fill the phone, so the ledger
        // never appeared. An empty store shows this title; a store
        // with rows shows the day summary instead.
        let empty = app.staticTexts["Nothing here yet"].firstMatch
        let daySummary = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "expenses ·")).firstMatch
        XCTAssertTrue(
            empty.waitForExistence(timeout: 4) || daySummary.waitForExistence(timeout: 2),
            "Activity list stayed off screen at large text"
        )
    }

    /// Search amounts used to clip off the right edge at the largest
    /// text size. The amount must stay fully on screen.
    @MainActor
    func testSearchAmountStaysVisibleAtLargeText() throws {
        // Eight random seeded titles often omit "Lunch", and the seeder
        // skips when the store already has rows. A backup always replaces
        // the store with one Lunch expense in dollars.
        let backup = FileManager.default.temporaryDirectory
            .appendingPathComponent("cashlens-search-lunch-\(UUID().uuidString).cashlens.json")
        let json = """
        {
          "schema": { "version": "2.0", "minimumReaderVersion": "2.0", "exportedAt": "2027-01-02T08:00:00Z", "appVersion": "2.4 (12)", "device": "iPhone" },
          "data": {
            "expenses": [
              { "id": "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb", "title": "Lunch", "amount": 24, "currency": "USD", "date": "2027-01-02T12:00:00Z", "category": "Food", "isFromSubscription": false, "isRefund": false }
            ],
            "subscriptions": [],
            "customCategories": [],
            "budgets": [],
            "deletedDefaultCategories": []
          },
          "preferences": { "selectedCurrency": "USD" }
        }
        """
        try json.write(to: backup, atomically: true, encoding: .utf8)

        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES",
            "-CLSeedBackupFile", backup.path,
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()

        let activity = app.tabBars.buttons["Activity"]
        XCTAssertTrue(activity.waitForExistence(timeout: 12), "Tab shell did not appear")
        activity.tap()

        let search = app.buttons["Search expenses"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 6), "Search expenses control missing")
        search.tap()

        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6), "Search field missing")
        field.tap()
        field.typeText("Lunch")

        let amount = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '$'")).firstMatch
        XCTAssertTrue(amount.waitForExistence(timeout: 6), "Search result amount missing")
        XCTAssertTrue(amount.isHittable, "Search result amount was clipped off screen")
        let screen = app.windows.firstMatch.frame
        XCTAssertLessThanOrEqual(amount.frame.maxX, screen.maxX + 1, "Search result amount ran off the right edge")
    }

    /// On a standard-width phone the search row has room for the
    /// category and the date. The category used to shrink to the
    /// short title above it, so "Education" rendered as "Educ…".
    @MainActor
    func testSearchCategoryNameStaysWholeOnAStandardPhone() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES",
            "-CLSeedExpenses", "120"
        ]
        app.launch()

        let activity = app.tabBars.buttons["Activity"]
        XCTAssertTrue(activity.waitForExistence(timeout: 12), "Tab shell did not appear")
        activity.tap()

        let search = app.buttons["Search expenses"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 6), "Search expenses control missing")
        search.tap()

        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6), "Search field missing")
        field.tap()
        field.typeText("Lunch")

        let category = app.staticTexts["Education"].firstMatch
        XCTAssertTrue(category.waitForExistence(timeout: 6), "Education search result missing")
        let font = UIFont.preferredFont(forTextStyle: .caption1)
        let needed = ("Education" as NSString).size(withAttributes: [.font: font]).width
        XCTAssertGreaterThanOrEqual(
            category.frame.width + 1.5,
            needed,
            "Search category name was truncated"
        )
    }

    /// At the largest text size, a one-word settings title such as
    /// "Subscriptions" used to hyphenate into "Subscrip- / tions".
    /// The title must stay on one line.
    @MainActor
    func testSettingsSubscriptionTitleStaysWholeAtLargeText() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()

        let you = app.tabBars.buttons["You"]
        XCTAssertTrue(you.waitForExistence(timeout: 12), "Tab shell did not appear")
        you.tap()

        let title = app.staticTexts["Subscriptions"].firstMatch
        for _ in 0..<8 where !title.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(title.waitForExistence(timeout: 4), "Subscriptions settings row missing")

        // The app is launched at Accessibility XXXL, but this runner
        // still measures UIFont at the simulator's own content size.
        // A whole "Subscriptions" line stays under 80pt; a wrap does not.
        XCTAssertLessThan(
            title.frame.height,
            80,
            "Subscriptions settings title broke across lines"
        )
    }

    /// The Pro card squeezed "CashLens Pro" and "Active" into a narrow
    /// column at the largest text size, so both hyphenated mid-word.
    @MainActor
    func testProCardStaysWholeAtLargeText() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ]
        app.launch()

        let you = app.tabBars.buttons["You"]
        XCTAssertTrue(you.waitForExistence(timeout: 12), "Tab shell did not appear")
        you.tap()

        let proTitle = app.staticTexts["CashLens Pro"].firstMatch
        let upgrade = app.staticTexts["Upgrade to Pro"].firstMatch
        if proTitle.waitForExistence(timeout: 4) {
            // Accessibility XXXL can wrap "CashLens Pro" onto two whole
            // words. A mid-word break grows past two lines. The runner
            // font is not the app's content size, so use the rendered height.
            XCTAssertEqual(proTitle.label, "CashLens Pro")
            XCTAssertLessThan(
                proTitle.frame.height,
                140,
                "CashLens Pro title broke mid-word"
            )
            let active = app.staticTexts["Active"].firstMatch
            XCTAssertTrue(active.waitForExistence(timeout: 2), "Active badge missing")
            XCTAssertEqual(active.label, "Active")
            // One Accessibility XXXL line of "Active" measures about 51pt.
            XCTAssertLessThan(
                active.frame.height,
                72,
                "Active badge broke across lines"
            )
        } else {
            XCTAssertTrue(upgrade.waitForExistence(timeout: 2), "Pro card missing")
        }
    }

    /// A leftover draft from an earlier sheet must not change the amount
    /// or title the next test types.
    @MainActor
    private func clearRestoredDraft(_ app: XCUIApplication) {
        if app.buttons["Refund mode on. Tap to mark as expense."].firstMatch.waitForExistence(timeout: 1) {
            app.buttons["Refund mode on. Tap to mark as expense."].firstMatch.tap()
        }
        let amountField = app.textFields.firstMatch
        if amountField.waitForExistence(timeout: 2),
           let value = amountField.value as? String,
           !value.isEmpty {
            amountField.tap()
            amountField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: value.count))
        }
        let titleField = app.textFields["What was it for?"].firstMatch
        if let title = titleField.value as? String, !title.isEmpty, title != "What was it for?" {
            titleField.tap()
            titleField.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: title.count))
        }
    }

    /// A refund can be linked to an earlier purchase, and the purchase
    /// then shows the refund.
    @MainActor
    func testRefundCanLinkToTheOriginalExpense() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES"
        ]
        app.launch()

        func saveExpense(amount: String, title: String, refund: Bool) {
            let add = app.buttons["Add expense"].firstMatch
            XCTAssertTrue(add.waitForExistence(timeout: 8), "Add expense button missing")
            add.tap()
            XCTAssertTrue(app.staticTexts["Add New"].firstMatch.waitForExistence(timeout: 6))
            clearRestoredDraft(app)
            let amountField = app.textFields.firstMatch
            XCTAssertTrue(amountField.waitForExistence(timeout: 5))
            amountField.tap()
            amountField.typeText(amount)
            let titleField = app.textFields["What was it for?"].firstMatch
            XCTAssertTrue(titleField.waitForExistence(timeout: 4))
            titleField.tap()
            titleField.typeText(title)
            if refund {
                app.buttons["Mark as refund"].firstMatch.tap()
                let link = app.buttons["Refund for None"].firstMatch
                XCTAssertTrue(link.waitForExistence(timeout: 4), "Refund for row missing")
                if !link.isHittable {
                    app.scrollViews.firstMatch.swipeUp()
                }
                link.tap()
                XCTAssertTrue(app.navigationBars["Refund for"].waitForExistence(timeout: 4), "Refund picker did not open")
                let original = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Link shoes")).firstMatch
                XCTAssertTrue(original.waitForExistence(timeout: 4), "Original expense missing from the refund picker")
                original.tap()
            }
            app.buttons["Add Expense"].firstMatch.tap()
            XCTAssertTrue(app.staticTexts[title].firstMatch.waitForExistence(timeout: 6), "\(title) did not appear")
        }

        saveExpense(amount: "40", title: "Link shoes", refund: false)
        saveExpense(amount: "10", title: "Shoe refund", refund: true)

        app.staticTexts["Link shoes"].firstMatch.tap()
        let refunded = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Refunded")).firstMatch
        XCTAssertTrue(refunded.waitForExistence(timeout: 6), "Original expense did not show the linked refund")
    }

    /// Custom interval: Every 3 months stays on the bill after save.
    @MainActor
    func testCustomSubscriptionIntervalSaves() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES"
        ]
        app.launch()

        // iPhone puts You in the tab bar. iPad puts the same tabs in
        // the top bar, where they are not tab-bar buttons.
        let you = app.tabBars.buttons["You"].exists
            ? app.tabBars.buttons["You"]
            : app.buttons["You"].firstMatch
        if !you.waitForExistence(timeout: 12) {
            XCTAssertTrue(app.radioButtons["You"].firstMatch.waitForExistence(timeout: 2), "Tab shell did not appear")
            app.radioButtons["You"].firstMatch.tap()
        } else {
            you.tap()
        }
        let subscriptions = app.staticTexts["Subscriptions"].firstMatch
        var attempts = 0
        while !subscriptions.isHittable && attempts < 8 {
            app.swipeUp()
            attempts += 1
        }
        XCTAssertTrue(subscriptions.waitForExistence(timeout: 4), "Subscriptions row missing")
        subscriptions.tap()

        let add = app.buttons["Add subscription"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 6), "Add subscription button missing")
        add.tap()

        let frequency = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "Billing frequency")).firstMatch
        XCTAssertTrue(frequency.waitForExistence(timeout: 6), "Frequency picker missing")
        frequency.tap()
        let custom = app.buttons["Custom…"].firstMatch
        XCTAssertTrue(custom.waitForExistence(timeout: 4), "Custom frequency missing")
        custom.tap()

        let stepper = app.steppers.firstMatch
        XCTAssertTrue(stepper.waitForExistence(timeout: 4), "Custom interval stepper missing")
        stepper.buttons["Increment"].tap()

        let name = app.textFields["Netflix, Spotify, Gym…"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 4), "Subscription name field missing")
        name.tap()
        name.typeText("Quarter filter")
        let amountField = app.textFields.firstMatch
        amountField.tap()
        amountField.typeText("30")

        let save = app.buttons["Add Subscription"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 4), "Add Subscription missing")
        save.tap()
        let label = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Every 3 months")).firstMatch
        XCTAssertTrue(label.waitForExistence(timeout: 6), "Custom interval label did not appear")
    }

    /// From January, stepping back to December must still include the
    /// expense logged at the end of December 31.
    @MainActor
    func testInsightsDecemberIncludesTheThirtyFirstAfterStepping() throws {
        let backup = FileManager.default.temporaryDirectory
            .appendingPathComponent("cashlens-dec31.cashlens.json")
        let json = """
        {
          "schema": { "version": "2.0", "minimumReaderVersion": "2.0", "exportedAt": "2027-01-02T08:00:00Z", "appVersion": "2.4 (12)", "device": "iPhone" },
          "data": {
            "expenses": [
              { "id": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "title": "Year end dinner", "amount": 31, "currency": "USD", "date": "2026-12-31T23:59:00Z", "category": "Food", "isFromSubscription": false, "isRefund": false }
            ],
            "subscriptions": [],
            "customCategories": [],
            "budgets": [],
            "deletedDefaultCategories": []
          },
          "preferences": {}
        }
        """
        try json.write(to: backup, atomically: true, encoding: .utf8)

        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES",
            "-CLSeedBackupFile", backup.path
        ]
        app.launch()

        let insights = app.tabBars.buttons["Insights"].exists
            ? app.tabBars.buttons["Insights"]
            : app.buttons["Insights"].firstMatch
        XCTAssertTrue(insights.waitForExistence(timeout: 12), "Insights tab missing")
        insights.tap()

        let previous = app.buttons["Previous period"].firstMatch
        let next = app.buttons["Next period"].firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 6), "Previous period missing")
        previous.tap()
        previous.tap()
        XCTAssertTrue(next.waitForExistence(timeout: 4), "Next period missing")
        next.tap()

        let decemberRange = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Dec", "31")
        ).firstMatch
        XCTAssertTrue(decemberRange.waitForExistence(timeout: 6), "December range did not include the 31st")
        let counted = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "$31.00")).firstMatch
        XCTAssertTrue(counted.waitForExistence(timeout: 6), "December 31 expense was left out of the Insights total")
    }

    @MainActor
    func testSplitExpenseShowsBalanceAndTodayCard() throws {
        let backup = FileManager.default.temporaryDirectory
            .appendingPathComponent("cashlens-split.cashlens.json")
        let json = """
        {
          "schema": { "version": "2.1", "minimumReaderVersion": "2.0", "exportedAt": "2027-01-02T08:00:00Z", "appVersion": "2.4 (12)", "device": "iPhone" },
          "data": {
            "expenses": [
              { "id": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "title": "Dinner", "amount": 30, "currency": "USD", "date": "2027-01-02T18:00:00Z", "category": "Food", "isFromSubscription": false, "isRefund": false, "splitMode": "equal", "splitYourShareMinor": 1000 }
            ],
            "subscriptions": [],
            "customCategories": [],
            "budgets": [],
            "deletedDefaultCategories": [],
            "people": [
              { "id": "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb", "name": "Priya", "colorIndex": 0, "createdAt": "2027-01-02T08:00:00Z", "isArchived": false }
            ],
            "splitShares": [
              { "id": "cccccccc-cccc-cccc-cccc-cccccccccccc", "expenseID": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "amountMinor": 1000, "sortIndex": 0 },
              { "id": "dddddddd-dddd-dddd-dddd-dddddddddddd", "expenseID": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "personID": "bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb", "amountMinor": 2000, "sortIndex": 1 }
            ]
          },
          "preferences": { "selectedCurrency": "USD" }
        }
        """
        try json.write(to: backup, atomically: true, encoding: .utf8)

        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES",
            "-CLSeedBackupFile", backup.path
        ]
        app.launch()

        let todayCard = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "You're owed")).firstMatch
        XCTAssertTrue(todayCard.waitForExistence(timeout: 12), "Today splits card missing while a balance is open")

        let you = app.tabBars.buttons["You"].exists ? app.tabBars.buttons["You"] : app.buttons["You"].firstMatch
        XCTAssertTrue(you.waitForExistence(timeout: 8), "You tab missing")
        you.tap()

        let splits = app.staticTexts["Splits"].firstMatch
        XCTAssertTrue(splits.waitForExistence(timeout: 6), "Splits row missing under You")
        splits.tap()

        let owed = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Priya owes you")).firstMatch
        XCTAssertTrue(owed.waitForExistence(timeout: 8), "Priya balance missing on Splits")
    }

    @MainActor
    func testSplitScreensStayReachableAtAccessibilityXXXL() throws {
        let backup = FileManager.default.temporaryDirectory
            .appendingPathComponent("cashlens-split-xxxl.cashlens.json")
        let json = """
        {
          "schema": { "version": "2.1", "minimumReaderVersion": "2.0", "exportedAt": "2027-01-02T08:00:00Z", "appVersion": "2.4 (12)", "device": "iPhone" },
          "data": {
            "expenses": [
              { "id": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "title": "Dinner at Social", "amount": 2400, "currency": "INR", "date": "2027-01-02T18:00:00Z", "category": "Food", "isFromSubscription": false, "isRefund": false, "splitMode": "equal", "splitYourShareMinor": 80000, "splitGroupID": "44444444-4444-4444-4444-444444444444" }
            ],
            "subscriptions": [],
            "customCategories": [],
            "budgets": [],
            "deletedDefaultCategories": [],
            "people": [
              { "id": "11111111-1111-1111-1111-111111111111", "name": "Priya", "colorIndex": 0, "createdAt": "2027-01-02T08:00:00Z", "isArchived": false },
              { "id": "22222222-2222-2222-2222-222222222222", "name": "Arjun", "colorIndex": 1, "createdAt": "2027-01-02T08:00:00Z", "isArchived": false }
            ],
            "splitShares": [
              { "id": "cccccccc-cccc-cccc-cccc-cccccccccccc", "expenseID": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "amountMinor": 80000, "sortIndex": 0 },
              { "id": "dddddddd-dddd-dddd-dddd-dddddddddddd", "expenseID": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "personID": "11111111-1111-1111-1111-111111111111", "amountMinor": 80000, "sortIndex": 1 },
              { "id": "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee", "expenseID": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "personID": "22222222-2222-2222-2222-222222222222", "amountMinor": 80000, "sortIndex": 2 }
            ],
            "splitGroups": [
              { "id": "44444444-4444-4444-4444-444444444444", "name": "Goa weekend", "emoji": "🏖️", "memberIDs": ["11111111-1111-1111-1111-111111111111", "22222222-2222-2222-2222-222222222222"], "isArchived": false, "simplifyDebts": true, "createdAt": "2027-01-02T08:00:00Z" }
            ]
          },
          "preferences": { "selectedCurrency": "INR", "myUPIID": "rushi@okaxis" }
        }
        """
        try json.write(to: backup, atomically: true, encoding: .utf8)

        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            "-CLSeedBackupFile", backup.path
        ]
        app.launch()

        let todayCard = app.buttons.containing(NSPredicate(format: "label CONTAINS %@", "You're owed")).firstMatch
        XCTAssertTrue(todayCard.waitForExistence(timeout: 12), "Today Splits card missing at XXXL")

        let add = app.buttons["Add expense"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 6), "Add expense missing at XXXL")
        add.tap()
        let amount = app.textFields.firstMatch
        XCTAssertTrue(amount.waitForExistence(timeout: 6), "Amount field missing")
        amount.tap()
        amount.typeText("2400")
        let split = app.buttons["Split, off"].firstMatch
        XCTAssertTrue(split.waitForExistence(timeout: 4), "Split pill missing at XXXL")
        split.tap()

        XCTAssertTrue(app.staticTexts["Split expense"].waitForExistence(timeout: 6), "Split sheet missing at XXXL")
        for mode in ["Equally", "Amounts", "Percent", "Shares"] {
            let chip = app.buttons[mode].firstMatch
            XCTAssertTrue(chip.waitForExistence(timeout: 4), "\(mode) missing at XXXL")
            chip.tap()
        }
        tapHittableClose(app)
        if app.buttons["Close"].firstMatch.waitForExistence(timeout: 2) {
            tapHittableClose(app)
        }

        let you = app.tabBars.buttons["You"].exists ? app.tabBars.buttons["You"] : app.buttons["You"].firstMatch
        XCTAssertTrue(you.waitForExistence(timeout: 6), "You tab missing")
        you.tap()
        let splits = app.staticTexts["Splits"].firstMatch
        var scrolls = 0
        while !splits.isHittable && scrolls < 12 {
            app.swipeUp()
            scrolls += 1
        }
        XCTAssertTrue(splits.waitForExistence(timeout: 4), "Splits row missing at XXXL")
        XCTAssertTrue(splits.isHittable, "Splits row was not hittable at XXXL")
        splits.tap()

        XCTAssertTrue(app.staticTexts["You're owed"].waitForExistence(timeout: 6), "Splits home missing at XXXL")
        let priya = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Priya owes you")).firstMatch
        XCTAssertTrue(priya.waitForExistence(timeout: 6), "Priya row missing at XXXL")
        priya.tap()
        XCTAssertTrue(app.buttons["Settle up"].waitForExistence(timeout: 6), "Settle up missing at XXXL")
        app.buttons["Settle up"].tap()
        XCTAssertTrue(app.staticTexts["Settle up"].waitForExistence(timeout: 6), "Settle up sheet missing at XXXL")
        XCTAssertTrue(app.buttons["Save"].waitForExistence(timeout: 4), "Settle up Save missing at XXXL")
        tapHittableClose(app)

        let remind = app.buttons["Remind"].firstMatch
        XCTAssertTrue(remind.waitForExistence(timeout: 4), "Remind missing at XXXL")
        remind.tap()
        let upiNote = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "CashLens can't see or confirm payments")).firstMatch
        XCTAssertTrue(upiNote.waitForExistence(timeout: 6), "UPI note missing at XXXL")
        let footer = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "nothing is sent by the app")).firstMatch
        var footerScrolls = 0
        while !footer.exists && footerScrolls < 4 {
            app.swipeUp()
            footerScrolls += 1
        }
        XCTAssertTrue(footer.waitForExistence(timeout: 4), "Reminder footer missing at XXXL")
        tapHittableClose(app)
        tapHittableClose(app)

        let trips = app.buttons["Trips"].firstMatch
        XCTAssertTrue(trips.waitForExistence(timeout: 4), "Trips segment missing at XXXL")
        trips.tap()
        let trip = app.staticTexts["Goa weekend"].firstMatch
        XCTAssertTrue(trip.waitForExistence(timeout: 6), "Trip row missing at XXXL")
        trip.tap()
        let simplify = app.buttons["Simplify"].firstMatch
        XCTAssertTrue(simplify.waitForExistence(timeout: 6), "Simplify missing at XXXL")
        var simplifyScrolls = 0
        while !simplify.isHittable && simplifyScrolls < 4 {
            app.swipeUp()
            simplifyScrolls += 1
        }
        XCTAssertTrue(simplify.isHittable, "Simplify was not hittable at XXXL")
        simplify.tap()
        let payment = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "pays")).firstMatch
        XCTAssertTrue(payment.waitForExistence(timeout: 6), "Suggested payment missing at XXXL")
    }

    @MainActor
    func testUnsplitUserDoesNotSeeTodaySplitsCard() throws {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES"
        ]
        app.launch()
        let today = app.tabBars.buttons["Today"].exists ? app.tabBars.buttons["Today"] : app.buttons["Today"].firstMatch
        XCTAssertTrue(today.waitForExistence(timeout: 12), "Today tab missing")
        let card = app.staticTexts["You're owed"]
        XCTAssertFalse(card.waitForExistence(timeout: 3), "Splits card showed with no open balance")
    }

    @MainActor
    func testFreeUserSeesTripsLockAndCanStillSplit() throws {
        let app = launchForTripAccess(forcePro: false, seedTrip: false)
        openSplits(app)
        let trips = app.buttons["Trips"].firstMatch
        XCTAssertTrue(trips.waitForExistence(timeout: 6), "Trips section missing for a free user")
        trips.tap()
        let locked = app.staticTexts["Trips are part of Pro."].firstMatch
        XCTAssertTrue(locked.waitForExistence(timeout: 6), "Locked trips line missing")
        locked.tap()
        let close = app.buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 8), "Soft paywall did not open from the trips lock")
        close.tap()
        XCTAssertTrue(app.buttons["People"].firstMatch.waitForExistence(timeout: 4), "Closing the paywall blocked Splits")
        app.buttons["People"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Splits"].firstMatch.waitForExistence(timeout: 4), "People splits disappeared")
    }

    @MainActor
    func testProUserCanOpenNewTrip() throws {
        let app = launchForTripAccess(forcePro: true, seedTrip: false)
        openSplits(app)
        app.buttons["Trips"].firstMatch.tap()
        XCTAssertFalse(app.staticTexts["Trips are part of Pro."].waitForExistence(timeout: 2), "Pro user saw the trips lock")
        let create = app.buttons["New trip"].firstMatch
        XCTAssertTrue(create.waitForExistence(timeout: 6), "New trip missing for Pro")
        create.tap()
        XCTAssertTrue(app.staticTexts["New trip"].waitForExistence(timeout: 6), "Trip editor did not open for Pro")
    }

    @MainActor
    func testLapsedUserCanViewShareAndSettleAnExistingTrip() throws {
        let app = launchForTripAccess(forcePro: false, seedTrip: true)
        openSplits(app)
        app.buttons["Trips"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Trips are part of Pro."].waitForExistence(timeout: 6), "Lapsed user lost the Pro line")
        let trip = app.staticTexts["Goa weekend"].firstMatch
        XCTAssertTrue(trip.waitForExistence(timeout: 6), "Existing trip was hidden after Pro lapsed")
        trip.tap()
        XCTAssertTrue(app.buttons["Share summary"].waitForExistence(timeout: 6), "Share missing on a lapsed trip")
        XCTAssertTrue(app.buttons["Record payment"].waitForExistence(timeout: 6), "Settlement missing on a lapsed trip")
        app.buttons["Record payment"].tap()
        XCTAssertTrue(app.staticTexts["Record payment"].waitForExistence(timeout: 6) || app.buttons["Save"].waitForExistence(timeout: 2), "Settlement sheet did not open")
    }

    private func launchForTripAccess(forcePro: Bool, seedTrip: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedOnboarding", "YES",
            "-hasLaunchedBefore", "YES",
            "-hasShownCurrencyPicker", "YES",
            "-hasAutoShownPaywall", "YES"
        ]
        app.launchArguments += ["-CLForcePro", forcePro ? "YES" : "NO"]
        if seedTrip {
            let backup = FileManager.default.temporaryDirectory.appendingPathComponent("cashlens-lapsed-trip.cashlens.json")
            let json = """
            {
              "schema": { "version": "2.1", "minimumReaderVersion": "2.0", "exportedAt": "2027-01-02T08:00:00Z", "appVersion": "2.4 (12)", "device": "iPhone" },
              "data": {
                "expenses": [
                  { "id": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "title": "Dinner at Social", "amount": 2400, "currency": "INR", "date": "2027-01-02T18:00:00Z", "category": "Food", "isFromSubscription": false, "isRefund": false, "splitMode": "equal", "splitYourShareMinor": 80000, "splitGroupID": "44444444-4444-4444-4444-444444444444" }
                ],
                "subscriptions": [],
                "customCategories": [],
                "budgets": [],
                "deletedDefaultCategories": [],
                "people": [
                  { "id": "11111111-1111-1111-1111-111111111111", "name": "Priya", "colorIndex": 0, "createdAt": "2027-01-02T08:00:00Z", "isArchived": false },
                  { "id": "22222222-2222-2222-2222-222222222222", "name": "Arjun", "colorIndex": 1, "createdAt": "2027-01-02T08:00:00Z", "isArchived": false }
                ],
                "splitShares": [
                  { "id": "cccccccc-cccc-cccc-cccc-cccccccccccc", "expenseID": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "amountMinor": 80000, "sortIndex": 0 },
                  { "id": "dddddddd-dddd-dddd-dddd-dddddddddddd", "expenseID": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "personID": "11111111-1111-1111-1111-111111111111", "amountMinor": 80000, "sortIndex": 1 },
                  { "id": "eeeeeeee-eeee-eeee-eeee-eeeeeeeeeeee", "expenseID": "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa", "personID": "22222222-2222-2222-2222-222222222222", "amountMinor": 80000, "sortIndex": 2 }
                ],
                "splitGroups": [
                  { "id": "44444444-4444-4444-4444-444444444444", "name": "Goa weekend", "emoji": "🏖️", "memberIDs": ["11111111-1111-1111-1111-111111111111", "22222222-2222-2222-2222-222222222222"], "isArchived": false, "simplifyDebts": true, "createdAt": "2027-01-02T08:00:00Z" }
                ]
              },
              "preferences": { "selectedCurrency": "INR" }
            }
            """
            try? json.write(to: backup, atomically: true, encoding: .utf8)
            app.launchArguments += ["-CLSeedBackupFile", backup.path]
        }
        app.launch()
        return app
    }

    /// Several sheets stay in the accessibility tree, each with a Close
    /// button. At accessibility sizes the first match is often not the
    /// one on screen, and tapping it does nothing.
    private func tapHittableClose(_ app: XCUIApplication) {
        let closes = app.buttons.matching(NSPredicate(format: "label == %@", "Close"))
        let hittable = closes.allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertNotNil(hittable, "No hittable Close button")
        hittable?.tap()
    }

    private func openSplits(_ app: XCUIApplication) {
        let you = app.tabBars.buttons["You"].exists ? app.tabBars.buttons["You"] : app.buttons["You"].firstMatch
        XCTAssertTrue(you.waitForExistence(timeout: 12), "You tab missing")
        you.tap()
        let splits = app.staticTexts["Splits"].firstMatch
        var scrolls = 0
        while !splits.isHittable && scrolls < 6 {
            app.swipeUp()
            scrolls += 1
        }
        XCTAssertTrue(splits.waitForExistence(timeout: 6), "Splits row missing")
        splits.tap()
        XCTAssertTrue(app.staticTexts["Splits"].firstMatch.waitForExistence(timeout: 6), "Splits home missing")
    }

    @MainActor
    func testLaunchPerformance() throws {
        if #available(macOS 10.15, iOS 13.0, tvOS 13.0, watchOS 7.0, *) {
            // This measures how long it takes to launch your application.
            measure(metrics: [XCTApplicationLaunchMetric()]) {
                XCUIApplication().launch()
            }
        }
    }
}
