import CoreData
import Foundation
import Testing
@testable import CashLens

struct AmountExpressionTests {
    @Test func addsWithPrecedence() {
        #expect(AmountExpressionEvaluator.evaluate("120+45", fractionDigits: 2, decimalSeparator: ".") == 165)
        #expect(AmountExpressionEvaluator.evaluate("2+3×4", fractionDigits: 2, decimalSeparator: ".") == 14)
        #expect(AmountExpressionEvaluator.evaluate("10−2×3", fractionDigits: 2, decimalSeparator: ".") == 4)
        #expect(AmountExpressionEvaluator.evaluate("8÷2+1", fractionDigits: 2, decimalSeparator: ".") == 5)
    }

    @Test func rejectsIncompleteAndNonPositive() {
        #expect(AmountExpressionEvaluator.evaluate("120+", fractionDigits: 2, decimalSeparator: ".") == nil)
        #expect(AmountExpressionEvaluator.evaluate("10÷0", fractionDigits: 2, decimalSeparator: ".") == nil)
        #expect(AmountExpressionEvaluator.evaluate("5−5", fractionDigits: 2, decimalSeparator: ".") == nil)
        #expect(AmountExpressionEvaluator.evaluate("3−8", fractionDigits: 2, decimalSeparator: ".") == nil)
    }

    @Test func acceptsCommaDecimalAndRounds() {
        #expect(AmountExpressionEvaluator.evaluate("1,5+1,5", fractionDigits: 2, decimalSeparator: ",") == 3)
        #expect(AmountExpressionEvaluator.evaluate("10÷3", fractionDigits: 2, decimalSeparator: ".") == 3.33)
        #expect(AmountExpressionEvaluator.evaluate("10÷3", fractionDigits: 0, decimalSeparator: ".") == 3)
    }

    @Test func padWriteBackDoesNotBecomeTheNextNumber() {
        var session = AmountKeypadSession()
        session.beginFreshOperand(currentPad: "120")
        #expect(session.padValue(forIncoming: "120") == nil)
        #expect(session.padValue(forIncoming: "") == "")
        #expect(session.padValue(forIncoming: "45") == "45")
        #expect(AmountKeypadSession.expression("120+", replacingTrailingOperandWith: "45") == "120+45")
    }

    @Test func padKeepsARepeatedSingleDigitAfterAnOperator() {
        var session = AmountKeypadSession()
        session.beginFreshOperand(currentPad: "1")
        #expect(session.padValue(forIncoming: "") == "")
        #expect(session.padValue(forIncoming: "1") == "1")
        #expect(AmountKeypadSession.expression("1+", replacingTrailingOperandWith: "1") == "1+1")
    }

    @Test func padDropsTheOldNumberWhenTheNextDigitIsTypedOntoIt() {
        var session = AmountKeypadSession()
        session.beginFreshOperand(currentPad: "120")
        #expect(session.padValue(forIncoming: "1204") == "4")
    }
}

struct RefundLinkingTests {
    private func expense(_ title: String, _ amount: Double, refund: Bool = false, link: UUID? = nil, day: Int = 1) -> Expense {
        Expense(
            title: title,
            amount: amount,
            currency: .usd,
            date: Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: day))!,
            category: .food,
            isRefund: refund,
            refundOfExpenseID: link
        )
    }

    @Test func linkingDoesNotChangeTheNetTotal() {
        let purchase = expense("Shoes", 80, day: 1)
        let unlinked = expense("Shoes", 80, day: 1)
        let refund = expense("Return", 20, refund: true, link: purchase.id, day: 2)
        let plainRefund = expense("Return", 20, refund: true, day: 2)
        #expect(RefundLinking.netTotal(of: [purchase, refund]) == RefundLinking.netTotal(of: [unlinked, plainRefund]))
        #expect(RefundLinking.netTotal(of: [purchase, refund]) == 60)
    }

    @Test func netDisplaySubtractsLinkedRefundsAndStopsAtZero() {
        let purchase = expense("Coat", 50)
        let first = expense("Partial", 20, refund: true, link: purchase.id, day: 2)
        let second = expense("Rest", 40, refund: true, link: purchase.id, day: 3)
        #expect(RefundLinking.displayedNet(of: purchase, in: [purchase, first]) == 30)
        #expect(RefundLinking.displayedNet(of: purchase, in: [purchase, first, second]) == 0)
    }

    @Test func sameDayPurchaseCanBeLinked() {
        let calendar = Calendar.current
        let morning = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 9))!
        let evening = calendar.date(from: DateComponents(year: 2026, month: 12, day: 4, hour: 21))!
        let nextDay = calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 8))!
        var purchase = expense("Shoes", 40)
        purchase.date = evening
        var later = expense("Tomorrow", 12)
        later.date = nextDay
        let rows = RefundLinking.candidates(forRefundOn: morning, excluding: nil, in: [purchase, later], calendar: calendar)
        #expect(rows.map(\.title) == ["Shoes"])
    }

    @Test func missingOriginalClearsTheLink() {
        let refund = expense("Return", 10, refund: true, link: UUID(), day: 2)
        let cleaned = RefundLinking.sanitized([refund])
        #expect(cleaned[0].refundOfExpenseID == nil)
        #expect(cleaned[0].isRefund)
    }

    @Test func cashLensCSVKeepsTheRefundFlagAndTheLink() {
        let csv = """
        Date,Title,Amount,Currency,Category,Custom Category,Notes,Tags,ID,Subscription ID,From Subscription,Is Refund,Payment Method,Refund Of
        2027-01-01T18:00:00Z,Backup shoes,40.00,USD,Shopping,,,,11111111-1111-1111-1111-111111111111,,false,false,,
        2027-01-01T19:00:00Z,Backup return,10.00,USD,Shopping,,,,22222222-2222-2222-2222-222222222222,,false,true,,11111111-1111-1111-1111-111111111111
        """
        let parsed = GenericCSVAdapter.parse(csv, fallbackCurrency: .usd)
        #expect(parsed.errors.isEmpty)
        #expect(parsed.expenses.count == 2)
        let shoes = parsed.expenses.first { $0.title == "Backup shoes" }
        let refund = parsed.expenses.first { $0.title == "Backup return" }
        #expect(shoes?.isRefund == false)
        #expect(refund?.isRefund == true)
        #expect(refund?.refundOfExpenseID == UUID(uuidString: "11111111-1111-1111-1111-111111111111"))
    }

    @Test func olderCashLensCSVWithoutALinkStillRestoresTheRefund() {
        let csv = """
        Date,Title,Amount,Currency,Category,Custom Category,Notes,Tags,ID,Subscription ID,From Subscription,Is Refund,Payment Method
        2027-01-01T19:00:00Z,Backup return,10.00,USD,Shopping,,,,22222222-2222-2222-2222-222222222222,,false,true,
        """
        let parsed = GenericCSVAdapter.parse(csv, fallbackCurrency: .usd)
        #expect(parsed.expenses.count == 1)
        #expect(parsed.expenses[0].isRefund)
        #expect(parsed.expenses[0].refundOfExpenseID == nil)
    }

    @Test func oldJSONDecodesWithoutALink() throws {
        let json = """
        {"id":"\(UUID().uuidString)","title":"Tea","amount":4,"currency":"USD","date":"2026-12-01T10:00:00Z","category":"Food","isRefund":true}
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(Expense.self, from: json)
        #expect(decoded.isRefund)
        #expect(decoded.refundOfExpenseID == nil)
    }
}

struct CustomIntervalTests {
    private let calendar = Calendar.current

    private func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 10))!
    }

    @Test func everyThreeMonthsClampsJanuaryThirtyFirst() {
        let next = Subscription.nextOccurrence(
            after: day(2026, 1, 31),
            anchor: day(2026, 1, 31),
            frequency: .monthly,
            intervalCount: 1,
            intervalUnit: "month",
            calendar: calendar
        )
        #expect(calendar.isDate(next, inSameDayAs: day(2026, 2, 28)))

        let quarter = Subscription.nextOccurrence(
            after: day(2026, 1, 31),
            anchor: day(2026, 1, 31),
            frequency: .monthly,
            intervalCount: 3,
            intervalUnit: "month",
            calendar: calendar
        )
        #expect(calendar.isDate(quarter, inSameDayAs: day(2026, 4, 30)))
    }

    @Test func leapDayYearStepClamps() {
        let next = Subscription.nextOccurrence(
            after: day(2024, 2, 29),
            anchor: day(2024, 2, 29),
            frequency: .yearly,
            intervalCount: 1,
            intervalUnit: "year",
            calendar: calendar
        )
        #expect(calendar.isDate(next, inSameDayAs: day(2025, 2, 28)))
    }

    @Test func countOfOneMatchesTheBaseFrequency() {
        let anchor = day(2026, 3, 10)
        let reference = day(2026, 3, 10)
        let base = Subscription.nextOccurrence(after: reference, anchor: anchor, frequency: .weekly, calendar: calendar)
        let custom = Subscription.nextOccurrence(
            after: reference,
            anchor: anchor,
            frequency: .weekly,
            intervalCount: 1,
            intervalUnit: "week",
            calendar: calendar
        )
        #expect(base == custom)
    }

    @Test func existingBiweeklyMathIsUnchanged() {
        #expect(Subscription.Frequency.biweekly.rawValue == "Biweekly")
        #expect(Subscription.Frequency.biweekly.monthlyEquivalent(of: 10) == 10 * 4.33 / 2)
        let next = Subscription.nextOccurrence(
            after: day(2026, 1, 5),
            anchor: day(2026, 1, 5),
            frequency: .biweekly,
            calendar: calendar
        )
        #expect(calendar.isDate(next, inSameDayAs: day(2026, 1, 19)))
    }

    @Test func customMonthlyEquivalentUsesTheSpecFormula() {
        var sub = Subscription(name: "Filter", amount: 30, currency: .usd, startDate: day(2026, 1, 1), frequency: .monthly, category: .utilities)
        sub.applyCustomInterval(count: 3, unit: "month")
        #expect(sub.frequency == .monthly)
        #expect(sub.monthlyEquivalentAmount() == 10)
        #expect(sub.scheduleLabel == "Every 3 months")

        sub.applyCustomInterval(count: 45, unit: "day")
        #expect(sub.frequency == .daily)
        #expect(sub.monthlyEquivalentAmount() == 30 * 30 / 45)
    }

    @Test func unknownUnitFallsBackToTheBaseFrequency() throws {
        var sub = Subscription(name: "Gym", amount: 20, currency: .usd, startDate: day(2026, 1, 1), frequency: .monthly, category: .health)
        sub.applyCustomInterval(count: 2, unit: "fortnight")
        #expect(sub.intervalCount == nil)
        #expect(sub.frequency == .monthly)
    }

    @Test func jsonRoundTripKeepsTheCustomIntervalAndTheBaseFrequency() throws {
        var sub = Subscription(name: "Domain", amount: 12, currency: .usd, startDate: day(2026, 1, 1), frequency: .yearly, category: .utilities)
        sub.applyCustomInterval(count: 2, unit: "year")
        sub.nextDueDate = day(2028, 1, 1)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(Subscription.self, from: encoder.encode(sub))
        #expect(decoded.frequency == .yearly)
        #expect(decoded.intervalCount == 2)
        #expect(decoded.intervalUnit == "year")

        // A 2.3 reader only looks at `frequency`. Dropping the new keys
        // must still leave a bill it can decode.
        var object = try JSONSerialization.jsonObject(with: encoder.encode(sub)) as! [String: Any]
        object.removeValue(forKey: "intervalCount")
        object.removeValue(forKey: "intervalUnit")
        let legacy = try decoder.decode(Subscription.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(legacy.frequency == .yearly)
        #expect(legacy.intervalCount == nil)
    }

    @Test func jsonBackupPreviewKeepsTheLinkAndTheCustomBill() throws {
        let json = """
        {
          "schema": { "version": "2.0", "minimumReaderVersion": "2.0", "exportedAt": "2027-01-02T08:00:00Z", "appVersion": "2.4 (12)", "device": "iPhone" },
          "data": {
            "expenses": [
              { "id": "11111111-1111-1111-1111-111111111111", "title": "Backup shoes", "amount": 40, "currency": "USD", "date": "2027-01-01T18:00:00Z", "category": "Shopping", "isFromSubscription": false, "isRefund": false },
              { "id": "22222222-2222-2222-2222-222222222222", "title": "Backup return", "amount": 10, "currency": "USD", "date": "2027-01-01T19:00:00Z", "category": "Shopping", "isFromSubscription": false, "isRefund": true, "refundOfExpenseID": "11111111-1111-1111-1111-111111111111" }
            ],
            "subscriptions": [
              { "id": "55555555-5555-5555-5555-555555555555", "name": "Backup filter", "amount": 30, "currency": "USD", "startDate": "2027-01-01T09:00:00Z", "frequency": "Monthly", "nextDueDate": "2027-04-01T09:00:00Z", "category": "Utilities", "isActive": true, "reminderEnabled": true, "reminderDaysBefore": 1, "intervalCount": 3, "intervalUnit": "month" }
            ],
            "customCategories": [],
            "budgets": [],
            "deletedDefaultCategories": []
          },
          "preferences": {}
        }
        """.data(using: .utf8)!
        let preview = try BackupImporter.preview(data: json, fileName: "from-24.cashlens.json", fallbackCurrency: .usd)
        let refund = preview.bundle.data.expenses.first { $0.isRefund }
        #expect(refund?.refundOfExpenseID == UUID(uuidString: "11111111-1111-1111-1111-111111111111"))
        let bill = try #require(preview.bundle.data.subscriptions.first)
        #expect(bill.frequency == .monthly)
        #expect(bill.intervalCount == 3)
        #expect(bill.intervalUnit == "month")
        #expect(bill.scheduleLabel == "Every 3 months")
    }

    @Test func legacySubscriptionCSVStillLoadsAndCustomColumnsRoundTrip() throws {
        let base = "55555555-5555-5555-5555-555555555555,Backup filter,30,USD,2027-01-01T09:00:00Z,Monthly,2027-04-01T09:00:00Z,Utilities,,,true,true,1"
        let plain = try Subscription(fromCSV: base)
        #expect(plain.frequency == .monthly)
        #expect(plain.intervalCount == nil)

        let custom = try Subscription(fromCSV: base + ",3,month")
        #expect(custom.frequency == .monthly)
        #expect(custom.intervalCount == 3)
        #expect(custom.scheduleLabel == "Every 3 months")
    }
}

struct StoreMigrationTests {
    @Test func cashLensTwoStoreOpensOnCashLensThreeWithItsRows() throws {
        let modelURL = try #require(Self.modelBundleURL())
        let modelRoot = try #require(NSManagedObjectModel(contentsOf: modelURL))
        _ = modelRoot

        let v2URL = modelURL.appendingPathComponent("CashLens 2.mom")
        let v2 = try #require(NSManagedObjectModel(contentsOf: v2URL))
        let storeURL = FileManager.default.temporaryDirectory.appendingPathComponent("cashlens-migrate-\(UUID().uuidString).sqlite")

        let writer = NSPersistentContainer(name: "CashLens", managedObjectModel: v2)
        writer.persistentStoreDescriptions.first?.url = storeURL
        var loadError: Error?
        writer.loadPersistentStores { _, error in loadError = error }
        #expect(loadError == nil)

        let expenseID = UUID()
        let context = writer.viewContext
        let expense = NSEntityDescription.insertNewObject(forEntityName: "ExpenseEntity", into: context)
        expense.setValue(expenseID, forKey: "id")
        expense.setValue("Migrated tea", forKey: "title")
        expense.setValue(4.5, forKey: "amount")
        expense.setValue("USD", forKey: "currency")
        expense.setValue(Date(), forKey: "date")
        expense.setValue("Food", forKey: "category")
        expense.setValue(true, forKey: "isRefund")

        let bill = NSEntityDescription.insertNewObject(forEntityName: "SubscriptionEntity", into: context)
        bill.setValue(UUID(), forKey: "id")
        bill.setValue("Gym", forKey: "name")
        bill.setValue(20.0, forKey: "amount")
        bill.setValue("USD", forKey: "currency")
        bill.setValue(Date(), forKey: "startDate")
        bill.setValue(Date(), forKey: "nextDueDate")
        bill.setValue("Biweekly", forKey: "frequency")
        bill.setValue("Health", forKey: "category")
        bill.setValue(true, forKey: "isActive")
        bill.setValue(true, forKey: "reminderEnabled")
        bill.setValue(1, forKey: "reminderDaysBefore")
        try context.save()

        let v3URL = modelURL.appendingPathComponent("CashLens 3.mom")
        let v3 = try #require(NSManagedObjectModel(contentsOf: v3URL))
        let reader = NSPersistentContainer(name: "CashLens", managedObjectModel: v3)
        let description = NSPersistentStoreDescription(url: storeURL)
        description.shouldMigrateStoreAutomatically = true
        description.shouldInferMappingModelAutomatically = true
        reader.persistentStoreDescriptions = [description]
        var migrateError: Error?
        reader.loadPersistentStores { _, error in migrateError = error }
        #expect(migrateError == nil)

        let request = NSFetchRequest<NSManagedObject>(entityName: "ExpenseEntity")
        let rows = try reader.viewContext.fetch(request)
        #expect(rows.count == 1)
        #expect(rows.first?.value(forKey: "title") as? String == "Migrated tea")
        #expect(rows.first?.value(forKey: "isRefund") as? Bool == true)
        #expect(rows.first?.value(forKey: "refundOfExpenseID") == nil)

        let bills = try reader.viewContext.fetch(NSFetchRequest<NSManagedObject>(entityName: "SubscriptionEntity"))
        #expect(bills.count == 1)
        #expect(bills.first?.value(forKey: "frequency") as? String == "Biweekly")
        #expect(bills.first?.value(forKey: "intervalCount") == nil)

        // App Lock and Pro live in UserDefaults, outside the store.
        // Use a private suite so this test cannot lock the host app.
        let suite = "cashlens.migration.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(true, forKey: "appLockEnabled")
        defaults.set("founder", forKey: "donorGrantType")
        #expect(defaults.bool(forKey: "appLockEnabled"))
        #expect(defaults.string(forKey: "donorGrantType") == "founder")
        defaults.removePersistentDomain(forName: suite)
    }

    /// The compiled model lives in the app bundle, not the test bundle.
    private static func modelBundleURL() -> URL? {
        let bundles = [Bundle.main] + Bundle.allBundles + Bundle.allFrameworks
        for bundle in bundles {
            if let url = bundle.url(forResource: "CashLens", withExtension: "momd") {
                return url
            }
        }
        return nil
    }
}
