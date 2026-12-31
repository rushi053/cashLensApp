//
//  CashLensTests.swift
//  CashLensTests
//
//  Created by Rushiraj Jadeja on 10/03/25.
//

import CoreData
import Foundation
import Testing
@testable import CashLens

struct SubscriptionScheduleTests {

    private let calendar = Calendar.current

    private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 10) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    private func monthly(start: Date) -> Subscription {
        Subscription(name: "Netflix", amount: 15.99, currency: .usd, startDate: start,
                     frequency: .monthly, category: .entertainment)
    }

    @Test func startTodayBillsOneCycleLater() {
        let now = day(2026, 10, 19, hour: 15)
        let due = Subscription.firstDueDate(startDate: day(2026, 10, 19), frequency: .monthly, now: now)
        #expect(due == day(2026, 11, 19))
    }

    @Test func pastStartIsDueOnNextOccurrenceNotOverdue() {
        let now = day(2026, 10, 19, hour: 15)
        let due = Subscription.firstDueDate(startDate: day(2026, 1, 25), frequency: .monthly, now: now)
        #expect(due == day(2026, 10, 25))
    }

    @Test func pastStartFallingTodayIsDueToday() {
        let now = day(2026, 10, 19, hour: 15)
        let due = Subscription.firstDueDate(startDate: day(2026, 9, 19), frequency: .monthly, now: now)
        #expect(due == day(2026, 10, 19))
    }

    @Test func markPaidAdvancesOneCycleEvenWhenOverdue() {
        var sub = monthly(start: day(2026, 1, 5))
        sub.nextDueDate = day(2026, 8, 5)
        sub.updateNextDueDate()
        #expect(sub.nextDueDate == day(2026, 9, 5))
    }

    @Test func overduePaymentIsLoggedOnItsDueDate() {
        var sub = monthly(start: day(2026, 1, 5))
        sub.nextDueDate = day(2026, 9, 5)
        #expect(sub.toExpense(now: day(2026, 10, 19)).date == day(2026, 9, 5))
    }

    @Test func monthEndAnchorKeepsItsDayAcrossPayments() {
        var sub = monthly(start: day(2026, 1, 31))
        sub.nextDueDate = day(2026, 2, 28)
        sub.updateNextDueDate()
        #expect(sub.nextDueDate == day(2026, 3, 31))
    }

    @Test func daysUntilNextCountsCalendarDays() {
        var sub = monthly(start: day(2026, 1, 5))
        let startOfToday = calendar.startOfDay(for: Date())
        sub.nextDueDate = startOfToday.addingTimeInterval(-60)
        #expect(sub.daysUntilNext == -1)
        sub.nextDueDate = startOfToday.addingTimeInterval(23 * 3600)
        #expect(sub.daysUntilNext == 0)
    }

    @Test func overdueReminderPointsAtNextRenewal() {
        var sub = monthly(start: day(2026, 1, 5))
        sub.nextDueDate = day(2026, 9, 5)
        #expect(sub.reminderTargetDate(now: day(2026, 10, 19)) == day(2026, 11, 5))
    }

    @Test func onTimePaymentIsLoggedNow() {
        var sub = monthly(start: day(2026, 1, 5))
        sub.nextDueDate = day(2026, 10, 19, hour: 18)
        let now = day(2026, 10, 19, hour: 9)
        #expect(sub.toExpense(now: now).date == now)
    }
}

struct MoneyFormatTests {

    private func indiaRegionFormatter(currencyCode: String) -> NumberFormatter {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_IN")
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        MoneyFormat.configure(f, currencyCode: currencyCode)
        return f
    }

    @Test func usdOnIndiaRegionUsesThousandsGrouping() {
        let f = indiaRegionFormatter(currencyCode: "USD")
        #expect(f.string(from: 114_594.13) == "114,594.13")
        #expect(f.string(from: 12_345_678.9) == "12,345,678.90")
    }

    @Test func inrKeepsLakhGrouping() {
        let f = indiaRegionFormatter(currencyCode: "INR")
        #expect(f.string(from: 114_594.13) == "1,14,594.13")
    }

    @Test func roundsHalfAwayFromZeroDespiteBinaryNoise() {
        #expect(MoneyFormat.rounded(3614.225, fractionDigits: 2) == 3614.23)
        #expect(MoneyFormat.rounded(0.125, fractionDigits: 2) == 0.13)
        #expect(MoneyFormat.rounded(-0.125, fractionDigits: 2) == -0.13)
        #expect(MoneyFormat.rounded(1234.5, fractionDigits: 0) == 1235)
        #expect(MoneyFormat.rounded(3614.2249, fractionDigits: 2) == 3614.22)
        #expect(MoneyFormat.rounded(-1e-13, fractionDigits: 2).sign == .plus)
    }

    @Test func summationOrderCannotChangeTheCent() {
        let amounts = [0.1, 0.2, 0.3, 1000.005, 2614.1, 0.01, -0.5]
        let forward = amounts.reduce(0, +)
        let backward = amounts.reversed().reduce(0, +)
        #expect(MoneyFormat.rounded(forward, fractionDigits: 2) == MoneyFormat.rounded(backward, fractionDigits: 2))
    }
}

struct BiweeklySubscriptionTests {

    private let calendar = Calendar.current
    /// One in-memory store for the suite. Extra `PersistenceController`
    /// instances reload the same model and make `SubscriptionEntity.entity()`
    /// ambiguous under the hosted test runner.
    private static let persistence = PersistenceController(inMemory: true)

    private func day(_ y: Int, _ m: Int, _ d: Int, hour: Int = 10, calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: hour))!
    }

    private func biweekly(start: Date, amount: Double = 20) -> Subscription {
        Subscription(name: "Paycheck gym", amount: amount, currency: .usd, startDate: start,
                     frequency: .biweekly, category: .health)
    }

    @Test func rawValueStaysBiweeklyAndLabelIsEveryTwoWeeks() {
        #expect(Subscription.Frequency.biweekly.rawValue == "Biweekly")
        #expect(Subscription.Frequency.biweekly.displayName == "Every 2 weeks")
        #expect(Subscription.Frequency.biweekly.description == "Every 2 weeks")
        #expect(Subscription.Frequency.biweekly.daysInterval == 14)
        #expect(Array(Subscription.Frequency.allCases) == [
            .daily, .weekly, .biweekly, .monthly, .quarterly, .yearly
        ])
    }

    @Test func startTodayBillsFourteenDaysLater() {
        let now = day(2026, 10, 19, hour: 15)
        let due = Subscription.firstDueDate(startDate: day(2026, 10, 19), frequency: .biweekly, now: now)
        #expect(due == day(2026, 11, 2))
    }

    @Test func futureStartBillsOneCycleAfterStart() {
        let now = day(2026, 10, 19, hour: 15)
        let due = Subscription.firstDueDate(startDate: day(2026, 10, 26), frequency: .biweekly, now: now)
        #expect(due == day(2026, 11, 9))
    }

    @Test func pastStartIsDueOnNextAnchoredOccurrence() {
        let now = day(2026, 10, 19, hour: 15)
        // Jan 5 + 14-day steps lands on Oct 12, then Oct 26.
        let due = Subscription.firstDueDate(startDate: day(2026, 1, 5), frequency: .biweekly, now: now)
        #expect(due == day(2026, 10, 26))
    }

    @Test func pastStartFallingTodayIsDueToday() {
        let now = day(2026, 10, 19, hour: 15)
        let due = Subscription.firstDueDate(startDate: day(2026, 10, 5), frequency: .biweekly, now: now)
        #expect(due == day(2026, 10, 19))
    }

    @Test func markPaidAdvancesOneCycleEvenWhenOverdue() {
        var sub = biweekly(start: day(2026, 1, 5))
        sub.nextDueDate = day(2026, 8, 3)
        sub.updateNextDueDate()
        #expect(sub.nextDueDate == day(2026, 8, 17))
        sub.updateNextDueDate()
        #expect(sub.nextDueDate == day(2026, 8, 31))
    }

    @Test func overdueReminderPointsAtNextBiweeklyRenewal() {
        var sub = biweekly(start: day(2026, 1, 5))
        sub.nextDueDate = day(2026, 8, 3)
        #expect(sub.reminderTargetDate(now: day(2026, 10, 19)) == day(2026, 10, 26))
    }

    @Test func reminderWindowUsesTheBiweeklyDueDate() {
        var sub = biweekly(start: day(2026, 1, 5))
        let due = calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        sub.nextDueDate = due
        sub.reminderDaysBefore = 1
        sub.reminderEnabled = true
        #expect(sub.shouldSendReminder)
        #expect(sub.reminderTargetDate() == due)
    }

    @Test func daylightSavingKeepsLocalTimeAcrossFourteenDays() {
        var eastern = Calendar(identifier: .gregorian)
        eastern.timeZone = TimeZone(identifier: "America/New_York")!

        // US spring-forward is 2026-03-08. Adding 14 × 86_400 seconds
        // would land at 11:00; Calendar week arithmetic keeps 10:00.
        let start = day(2026, 3, 6, hour: 10, calendar: eastern)
        let next = Subscription.nextOccurrence(
            after: start,
            anchor: start,
            frequency: .biweekly,
            calendar: eastern
        )
        #expect(next == day(2026, 3, 20, hour: 10, calendar: eastern))
        #expect(eastern.component(.hour, from: next) == 10)

        let stepped = Subscription.calculateNextDueDate(from: start, frequency: .biweekly)
        // calculateNextDueDate uses Calendar.current; still assert the
        // dedicated calendar path above, and that the helper advances.
        #expect(stepped > start)
    }

    @Test func monthlyEquivalentIsHalfOfWeekly() {
        let amount = 20.0
        #expect(Subscription.Frequency.weekly.monthlyEquivalent(of: amount) == amount * 4.33)
        #expect(Subscription.Frequency.biweekly.monthlyEquivalent(of: amount) == amount * 4.33 / 2)
    }

    @Test @MainActor func viewModelMonthlyTotalIncludesBiweekly() {
        let viewModel = SubscriptionViewModel(context: Self.persistence.container.viewContext)
        var weekly = Subscription(name: "Weekly", amount: 10, currency: .usd,
                                  startDate: Date(), frequency: .weekly, category: .other)
        var biweeklySub = biweekly(start: Date(), amount: 10)
        weekly.isActive = true
        biweeklySub.isActive = true
        viewModel.subscriptions = [weekly, biweeklySub]
        #expect(viewModel.monthlyEquivalentAmount(for: biweeklySub) == 10 * 4.33 / 2)
        #expect(viewModel.totalMonthlyAmount == (10 * 4.33) + (10 * 4.33 / 2))
    }

    @Test func groupedListingOrderIncludesBiweeklyBetweenWeeklyAndMonthly() {
        let order: [Subscription.Frequency] = [
            .daily, .weekly, .biweekly, .monthly, .quarterly, .yearly
        ]
        #expect(order == Array(Subscription.Frequency.allCases))

        let subs = [
            biweekly(start: Date()),
            Subscription(name: "Netflix", amount: 15, currency: .usd, startDate: Date(),
                         frequency: .monthly, category: .entertainment)
        ]
        let grouped = Dictionary(grouping: subs, by: \.frequency)
        let visible = order.compactMap { freq -> Subscription.Frequency? in
            guard let items = grouped[freq], !items.isEmpty else { return nil }
            return freq
        }
        #expect(visible == [.biweekly, .monthly])
    }

    @Test func coreDataRoundTripKeepsBiweeklyAndExistingFrequencies() throws {
        let context = Self.persistence.container.viewContext

        let originalFrequencies: [Subscription.Frequency] = [
            .daily, .weekly, .monthly, .quarterly, .yearly
        ]
        var stored: [Subscription] = originalFrequencies.map { frequency in
            Subscription(name: frequency.rawValue, amount: 9, currency: .usd,
                         startDate: day(2026, 1, 5), frequency: frequency, category: .other)
        }
        stored.append(biweekly(start: day(2026, 1, 5)))

        for subscription in stored {
            _ = SubscriptionEntity.fromSubscription(subscription, context: context)
        }
        try context.save()

        let fetched = try context.fetch(NSFetchRequest<SubscriptionEntity>(entityName: "SubscriptionEntity"))
        let reloaded = fetched.toSubscriptions()
        for subscription in stored {
            let match = reloaded.first { $0.id == subscription.id }
            #expect(match?.frequency == subscription.frequency)
            #expect(match?.frequency.rawValue == subscription.frequency.rawValue)
        }

        let biweeklyEntity = fetched.first { $0.name == "Paycheck gym" }
        #expect(biweeklyEntity?.frequency == "Biweekly")

        var edited = reloaded.first { $0.frequency == .monthly }!
        edited.frequency = .biweekly
        let monthlyEntity = fetched.first { $0.name == "Monthly" }
        monthlyEntity?.updateFromSubscription(edited)
        try context.save()
        #expect(monthlyEntity?.toSubscription().frequency == .biweekly)
        #expect(monthlyEntity?.frequency == "Biweekly")

        for frequency in originalFrequencies where frequency != .monthly {
            let entity = fetched.first { $0.name == frequency.rawValue }
            #expect(entity?.frequency == frequency.rawValue)
        }
    }

    @Test func unknownStoredFrequencyStillFallsBackToMonthly() {
        let context = Self.persistence.container.viewContext
        let entity = SubscriptionEntity(context: context)
        entity.id = UUID()
        entity.name = "Legacy"
        entity.amount = 5
        entity.currency = "USD"
        entity.startDate = Date()
        entity.frequency = "Fortnightly"
        entity.nextDueDate = Date()
        entity.category = "Other"
        entity.isActive = true
        entity.reminderEnabled = true
        entity.reminderDaysBefore = 1
        #expect(entity.toSubscription().frequency == .monthly)
        #expect(Subscription.Frequency(rawValue: "Biweekly") == .biweekly)
    }

    @Test func jsonAndCSVRoundTripBiweekly() throws {
        var sub = biweekly(start: day(2026, 1, 5), amount: 12.5)
        sub.nextDueDate = day(2026, 1, 19)
        sub.notes = "Every other Friday"

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(Subscription.self, from: encoder.encode(sub))
        #expect(decoded.frequency == .biweekly)
        #expect(decoded.amount == 12.5)
        #expect(decoded.nextDueDate == sub.nextDueDate)

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        let csv = [
            sub.id.uuidString,
            sub.name,
            "12.5",
            sub.currency.rawValue,
            iso.string(from: sub.startDate),
            sub.frequency.rawValue,
            iso.string(from: sub.nextDueDate),
            sub.category.rawValue,
            "",
            sub.notes ?? "",
            "true",
            "true",
            "1"
        ].joined(separator: ",")
        let fromCSV = try Subscription(fromCSV: csv)
        #expect(fromCSV.frequency == .biweekly)
        #expect(fromCSV.name == sub.name)
        #expect(fromCSV.amount == 12.5)
    }

    @Test func forecastPlacesBiweeklyChargesFourteenDaysApart() {
        let now = day(2026, 10, 19, hour: 12)
        var sub = biweekly(start: day(2026, 10, 6), amount: 30)
        sub.nextDueDate = day(2026, 10, 20)
        // ForecastEngine suppresses the overlay when history is insufficient.
        let history: [Expense] = (1...20).map { offset in
            Expense(
                title: "Coffee",
                amount: 4,
                currency: .usd,
                date: calendar.date(byAdding: .day, value: -offset, to: now) ?? now,
                category: .food
            )
        }
        let forecast = ForecastEngine.compute(
            history: history,
            upcomingSubscriptions: [sub],
            horizonDays: 30,
            now: now
        )
        let chargeDays = forecast.points
            .filter { $0.subscriptionAmount > 0 }
            .map { calendar.startOfDay(for: $0.date) }
        #expect(chargeDays.contains(calendar.startOfDay(for: day(2026, 10, 20))))
        #expect(chargeDays.contains(calendar.startOfDay(for: day(2026, 11, 3))))
        #expect(chargeDays.contains(calendar.startOfDay(for: day(2026, 11, 17))))
        #expect(forecast.projectedSubscriptionTotal == 90)
    }

    @Test func widgetSnapshotIncludesABiweeklyBillDueSoon() {
        let now = day(2026, 10, 19, hour: 12)
        var sub = biweekly(start: day(2026, 10, 6), amount: 18)
        sub.nextDueDate = day(2026, 10, 22)
        let snapshot = WidgetSnapshotBuilder.build(
            .init(
                expenses: [],
                budgets: [],
                subscriptions: [sub],
                customCategories: [],
                templates: [],
                currencyCode: "USD",
                userName: "Test",
                activeThemeId: "classic",
                isPro: true,
                now: now
            )
        )
        #expect(snapshot.upcomingSubscriptions.contains { $0.id == sub.id.uuidString && $0.amount == 18 })
    }
}

struct AmountExpressionTests {
    /// Mirrors ExpenseViewModel.parseAmount so these tests stay honest
    /// about what a plain amount already accepts.
    private func parse(_ raw: String) -> Double? {
        let cleaned = raw
            .replacingOccurrences(of: "[^0-9.,]", with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return nil }
        let locale = NumberFormatter()
        locale.numberStyle = .decimal
        locale.locale = Locale(identifier: "en_US")
        if let number = locale.number(from: cleaned) { return number.doubleValue }
        let dot = NumberFormatter()
        dot.decimalSeparator = "."
        if let number = dot.number(from: cleaned) { return number.doubleValue }
        let comma = NumberFormatter()
        comma.decimalSeparator = ","
        if let number = comma.number(from: cleaned) { return number.doubleValue }
        return nil
    }

    @Test func plainAmountsStayOnTheExistingParser() {
        #expect(AmountExpression.value(of: "12.50", parse: parse) == 12.50)
        #expect(AmountExpression.value(of: "1,234.56", parse: parse) == 1234.56)
        #expect(AmountExpression.isExpression("12.50") == false)
        #expect(AmountExpression.isExpression("1,234.56") == false)
        // Shared parser still strips operators. Add Expense must not
        // send an expression through it, or 120+45 would save as 12045.
        #expect(parse("120+45") == 12045)
    }

    @Test func leadingMinusIsNotTreatedAsAnExpression() {
        #expect(AmountExpression.isExpression("-12") == false)
        #expect(AmountExpression.value(of: "-12", parse: parse) == parse("-12"))
    }

    @Test func addsAndMultiplies() {
        #expect(AmountExpression.value(of: "120+45", parse: parse) == 165)
        #expect(AmountExpression.value(of: "12*3", parse: parse) == 36)
        #expect(AmountExpression.value(of: "12×3", parse: parse) == 36)
        #expect(AmountExpression.value(of: "20÷4", parse: parse) == 5)
    }

    @Test func multiplyBindsTighterThanAdd() {
        #expect(AmountExpression.value(of: "10+2*3", parse: parse) == 16)
        #expect(AmountExpression.value(of: "10-2*3", parse: parse) == 4)
    }

    @Test func groupingStaysInsideEachOperand() {
        #expect(AmountExpression.value(of: "1,234+10", parse: parse) == 1244)
    }

    @Test func commaDecimalOperandsParseLikeAPlainAmount() {
        let commaParse: (String) -> Double? = { raw in
            let formatter = NumberFormatter()
            formatter.decimalSeparator = ","
            return formatter.number(from: raw)?.doubleValue
        }
        #expect(AmountExpression.value(of: "12,5+1,5", parse: commaParse) == 14)
    }

    @Test func incompleteOrImpossibleExpressionsAreRejected() {
        #expect(AmountExpression.value(of: "120+", parse: parse) == nil)
        #expect(AmountExpression.value(of: "+45", parse: parse) == nil)
        #expect(AmountExpression.value(of: "10/0", parse: parse) == nil)
        #expect(AmountExpression.value(of: "12**3", parse: parse) == nil)
    }

    @Test func equalsWritesAPlainNumberTheParserAccepts() {
        #expect(AmountExpression.plainString(for: 165) == "165")
        #expect(parse(AmountExpression.plainString(for: 14.5)) == 14.5)
    }
}

struct DaysLeftPhraseTests {
    @Test func singularAndPlural() {
        #expect(Budget.daysLeftPhrase(1) == "1 day left")
        #expect(Budget.daysLeftPhrase(2) == "2 days left")
        #expect(Budget.daysLeftPhrase(0) == "0 days left")
    }
}
