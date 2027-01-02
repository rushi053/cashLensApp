import Foundation

/// Moves an Insights date range by one day, week, month, or year.
///
/// Preset ranges are rebuilt from the shifted start. Adding a month to
/// the inclusive end date clamps: Dec 31 becomes Nov 30, and stepping
/// forward from Nov 30 lands on Dec 30, which drops the 31st.
///
/// A custom range is not a full preset period. Its start moves by the
/// selected unit, and the end follows so the inclusive day count stays
/// the same. That keeps a custom range that ends on the 31st from being
/// shortened when the destination month is shorter.
enum PeriodRangeShifter {
    struct InclusiveRange: Equatable {
        var start: Date
        var end: Date
    }

    static func shifted(
        start: Date,
        end: Date,
        timeFrame: ExpenseViewModel.TimeFrame,
        direction: Int,
        calendar: Calendar = .current
    ) -> InclusiveRange? {
        guard timeFrame != .all, direction != 0 else { return nil }

        let startDay = calendar.startOfDay(for: start)
        let endDay = calendar.startOfDay(for: end)
        guard endDay >= startDay else { return nil }

        if isPresetAligned(start: startDay, end: endDay, timeFrame: timeFrame, calendar: calendar) {
            guard let shiftedStart = shiftStart(startDay, timeFrame: timeFrame, direction: direction, calendar: calendar) else {
                return nil
            }
            return inclusivePresetRange(for: timeFrame, containing: shiftedStart, calendar: calendar)
        }

        guard let newStart = shiftStart(startDay, timeFrame: timeFrame, direction: direction, calendar: calendar) else {
            return nil
        }
        let dayCount = calendar.dateComponents([.day], from: startDay, to: endDay).day ?? 0
        guard let newEnd = calendar.date(byAdding: .day, value: dayCount, to: newStart) else { return nil }
        return InclusiveRange(start: newStart, end: newEnd)
    }

    static func inclusivePresetRange(
        for timeFrame: ExpenseViewModel.TimeFrame,
        containing referenceDate: Date,
        calendar: Calendar = .current
    ) -> InclusiveRange? {
        guard timeFrame != .all else { return nil }
        let range = timeFrame.dateRange(referenceDate: referenceDate, calendar: calendar)
        let end = calendar.date(byAdding: .day, value: -1, to: range.end) ?? range.end
        return InclusiveRange(start: calendar.startOfDay(for: range.start), end: calendar.startOfDay(for: end))
    }

    private static func isPresetAligned(
        start: Date,
        end: Date,
        timeFrame: ExpenseViewModel.TimeFrame,
        calendar: Calendar
    ) -> Bool {
        guard let preset = inclusivePresetRange(for: timeFrame, containing: start, calendar: calendar) else {
            return false
        }
        return calendar.isDate(start, inSameDayAs: preset.start)
            && calendar.isDate(end, inSameDayAs: preset.end)
    }

    private static func shiftStart(
        _ start: Date,
        timeFrame: ExpenseViewModel.TimeFrame,
        direction: Int,
        calendar: Calendar
    ) -> Date? {
        switch timeFrame {
        case .day:
            return calendar.date(byAdding: .day, value: direction, to: start)
        case .week:
            return calendar.date(byAdding: .day, value: direction * 7, to: start)
        case .month:
            return calendar.date(byAdding: .month, value: direction, to: start)
        case .year:
            return calendar.date(byAdding: .year, value: direction, to: start)
        case .all:
            return nil
        }
    }
}
