import Foundation
import Testing
@testable import CashLens

struct PeriodRangeShifterTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    @Test func monthStepsCoverTheWholeMonthIncludingTheLastEvening() throws {
        let months = [
            (2027, 1, 31),
            (2027, 2, 28),
            (2028, 2, 29),
            (2027, 3, 31),
            (2027, 4, 30),
            (2027, 11, 30),
            (2026, 12, 31)
        ]

        for (year, month, lastDay) in months {
            let start = try date(year, month, 1)
            let end = try date(year, month, lastDay)
            let back = try #require(PeriodRangeShifter.shifted(
                start: start, end: end, timeFrame: .month, direction: -1, calendar: calendar
            ))
            let forward = try #require(PeriodRangeShifter.shifted(
                start: back.start, end: back.end, timeFrame: .month, direction: 1, calendar: calendar
            ))

            #expect(calendar.isDate(forward.start, inSameDayAs: start))
            #expect(calendar.isDate(forward.end, inSameDayAs: end))
            #expect(calendar.component(.day, from: forward.start) == 1)
            #expect(calendar.component(.day, from: forward.end) == lastDay)

            let lastEvening = try date(year, month, lastDay, hour: 23, minute: 59)
            let included = ExpenseFilter.apply(
                expenses: [expense(on: lastEvening)],
                category: nil,
                customCategoryId: nil,
                timeFrame: .all,
                dateRangeStart: forward.start,
                dateRangeEnd: forward.end,
                calendar: calendar
            )
            #expect(included.count == 1)
        }
    }

    @Test func decemberRoundTripKeepsTheThirtyFirst() throws {
        // The reported path: January, back to December, and the old
        // stepper rebuilt December as Dec 1–Dec 30.
        let january = try #require(PeriodRangeShifter.inclusivePresetRange(
            for: .month, containing: try date(2027, 1, 15), calendar: calendar
        ))
        let december = try #require(PeriodRangeShifter.shifted(
            start: january.start, end: january.end, timeFrame: .month, direction: -1, calendar: calendar
        ))
        #expect(calendar.component(.month, from: december.start) == 12)
        #expect(calendar.component(.day, from: december.start) == 1)
        #expect(calendar.component(.day, from: december.end) == 31)

        let november = try #require(PeriodRangeShifter.shifted(
            start: december.start, end: december.end, timeFrame: .month, direction: -1, calendar: calendar
        ))
        let backToDecember = try #require(PeriodRangeShifter.shifted(
            start: november.start, end: november.end, timeFrame: .month, direction: 1, calendar: calendar
        ))
        #expect(calendar.isDate(backToDecember.end, inSameDayAs: try date(2026, 12, 31)))
    }

    @Test func februaryStepsForwardToTheLastDayOfMarch() throws {
        let february = try #require(PeriodRangeShifter.inclusivePresetRange(
            for: .month, containing: try date(2027, 2, 10), calendar: calendar
        ))
        #expect(calendar.component(.day, from: february.end) == 28)

        let march = try #require(PeriodRangeShifter.shifted(
            start: february.start, end: february.end, timeFrame: .month, direction: 1, calendar: calendar
        ))
        #expect(calendar.component(.day, from: march.start) == 1)
        #expect(calendar.component(.day, from: march.end) == 31)
    }

    @Test func yearStepsAcrossLeapYearKeepDecemberThirtyFirst() throws {
        let leapYear = try #require(PeriodRangeShifter.inclusivePresetRange(
            for: .year, containing: try date(2028, 6, 1), calendar: calendar
        ))
        #expect(calendar.isDate(leapYear.start, inSameDayAs: try date(2028, 1, 1)))
        #expect(calendar.isDate(leapYear.end, inSameDayAs: try date(2028, 12, 31)))

        let previous = try #require(PeriodRangeShifter.shifted(
            start: leapYear.start, end: leapYear.end, timeFrame: .year, direction: -1, calendar: calendar
        ))
        #expect(calendar.isDate(previous.start, inSameDayAs: try date(2027, 1, 1)))
        #expect(calendar.isDate(previous.end, inSameDayAs: try date(2027, 12, 31)))

        let backToLeap = try #require(PeriodRangeShifter.shifted(
            start: previous.start, end: previous.end, timeFrame: .year, direction: 1, calendar: calendar
        ))
        #expect(calendar.isDate(backToLeap.end, inSameDayAs: try date(2028, 12, 31)))

        let leapEvening = try date(2028, 2, 29, hour: 23, minute: 59)
        let included = ExpenseFilter.apply(
            expenses: [expense(on: leapEvening)],
            category: nil,
            customCategoryId: nil,
            timeFrame: .all,
            dateRangeStart: backToLeap.start,
            dateRangeEnd: backToLeap.end,
            calendar: calendar
        )
        #expect(included.count == 1)

        let lastEvening = try date(2028, 12, 31, hour: 23, minute: 59)
        let yearEnd = ExpenseFilter.apply(
            expenses: [expense(on: lastEvening)],
            category: nil,
            customCategoryId: nil,
            timeFrame: .all,
            dateRangeStart: backToLeap.start,
            dateRangeEnd: backToLeap.end,
            calendar: calendar
        )
        #expect(yearEnd.count == 1)
    }

    @Test func dayAndWeekStepsKeepTheLastIncludedDay() throws {
        let day = try date(2026, 12, 31)
        let previousDay = try #require(PeriodRangeShifter.shifted(
            start: day, end: day, timeFrame: .day, direction: -1, calendar: calendar
        ))
        let backToDay = try #require(PeriodRangeShifter.shifted(
            start: previousDay.start, end: previousDay.end, timeFrame: .day, direction: 1, calendar: calendar
        ))
        #expect(calendar.isDate(backToDay.start, inSameDayAs: day))
        #expect(calendar.isDate(backToDay.end, inSameDayAs: day))

        let week = try #require(PeriodRangeShifter.inclusivePresetRange(
            for: .week, containing: try date(2026, 12, 31), calendar: calendar
        ))
        let previousWeek = try #require(PeriodRangeShifter.shifted(
            start: week.start, end: week.end, timeFrame: .week, direction: -1, calendar: calendar
        ))
        let backToWeek = try #require(PeriodRangeShifter.shifted(
            start: previousWeek.start, end: previousWeek.end, timeFrame: .week, direction: 1, calendar: calendar
        ))
        #expect(calendar.isDate(backToWeek.start, inSameDayAs: week.start))
        #expect(calendar.isDate(backToWeek.end, inSameDayAs: week.end))

        let span = calendar.dateComponents([.day], from: backToWeek.start, to: backToWeek.end).day
        #expect(span == 6)

        let lastEvening = calendar.date(bySettingHour: 23, minute: 59, second: 0, of: backToWeek.end)!
        let included = ExpenseFilter.apply(
            expenses: [expense(on: lastEvening)],
            category: nil,
            customCategoryId: nil,
            timeFrame: .all,
            dateRangeStart: backToWeek.start,
            dateRangeEnd: backToWeek.end,
            calendar: calendar
        )
        #expect(included.count == 1)
    }

    @Test func customRangeKeepsItsDayCountWhenTheMonthIsShorter() throws {
        let start = try date(2026, 12, 20)
        let end = try date(2026, 12, 31)
        let back = try #require(PeriodRangeShifter.shifted(
            start: start, end: end, timeFrame: .month, direction: -1, calendar: calendar
        ))
        #expect(calendar.isDate(back.start, inSameDayAs: try date(2026, 11, 20)))
        let span = calendar.dateComponents([.day], from: back.start, to: back.end).day
        #expect(span == 11)
        #expect(calendar.isDate(back.end, inSameDayAs: try date(2026, 12, 1)))
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) throws -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        return try #require(calendar.date(from: components))
    }

    private func expense(on date: Date) -> Expense {
        Expense(
            title: "Last evening",
            amount: 31,
            currency: .usd,
            date: date,
            category: .food
        )
    }
}
