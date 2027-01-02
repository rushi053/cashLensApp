import SwiftUI

/// Month-grid calendar for browsing expenses by day.
///
/// Complements the existing `SpendingHeatmap` which shows *intensity* — the
/// calendar is a *browsing* surface: tap a day to see its expenses, edit them,
/// or jump back to the editor. The view never mutates Core Data directly;
/// edits and deletes round-trip through `ExpenseViewModel` exactly the way
/// `AllExpensesView` does, so the two surfaces stay perfectly consistent.
///
/// Performance: the per-day aggregation runs on a `Task.detached` whenever
/// the visible month changes, so swiping between months never blocks the
/// main thread even with thousands of expenses. We dedupe and cache the
/// month payload so re-rendering the grid is just a dictionary lookup.
struct ExpenseCalendarView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject var viewModel: ExpenseViewModel
    @EnvironmentObject var categoryViewModel: CategoryViewModel

    /// v2: the calendar is also a first-class view mode inside the
    /// Activity tab (List | Calendar toggle). When embedded there it
    /// must not wrap itself in a `NavigationView` or show the sheet
    /// chrome (Close button) — Activity provides the navigation
    /// context. The legacy sheet presentation passes `false`
    /// (default) and keeps its existing behavior.
    var isEmbedded: Bool = false

    /// Owner-held day selection. Activity passes one so the selection
    /// survives a Duo fold / Split View resize that moves the day list
    /// between the stacked and side-by-side layouts. `nil` → internal.
    var selection: Binding<Date?>? = nil

    /// `false` on regular-width Activity, where the selected day's list
    /// lives in the detail pane beside the month instead of under it.
    var showsDayDetailInline: Bool = true

    /// Receives the selected day's entries (date-descending, already
    /// aggregated off-main) whenever the selection or the month data
    /// changes — the detail pane renders them without re-scanning.
    var onSelectedDayEntries: (([Expense]) -> Void)? = nil

    @State private var visibleMonth: Date = Calendar.current.startOfMonth(for: Date())
    @State private var internalSelectedDay: Date? = nil

    private var selectedDay: Date? {
        get { selection?.wrappedValue ?? internalSelectedDay }
        nonmutating set {
            if let selection { selection.wrappedValue = newValue } else { internalSelectedDay = newValue }
        }
    }
    @State private var monthAggregate: MonthAggregate = .empty
    @State private var aggregationTask: Task<Void, Never>? = nil
    @State private var editingExpense: Expense? = nil
    @State private var animateGridIn = false
    /// Guards the `.onAppear` work. When embedded as Activity's
    /// calendar mode the view stays mounted across tab switches, so
    /// without this every revisit to the tab re-ran a full month
    /// aggregation (data changes are already covered by the
    /// `viewModel.$expenses` subscription, which also emits once on
    /// mount) and re-entered the entrance-animation window.
    @State private var hasAppeared = false

    private let calendar = Calendar.current

    private static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        return f
    }()

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEE, MMM d")
        return f
    }()

    var body: some View {
        Group {
            if isEmbedded {
                // Activity tab hosts us inside its own navigation
                // context — no NavigationView, no sheet chrome.
                calendarContent
            } else {
                NavigationStack {
                    calendarContent
                        .navigationTitle("Calendar")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            // "Done" text action — matches the other
                            // nav-chrome utility sheets instead of a
                            // one-off grey X chip.
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Done") {
                                    HapticManager.shared.lightTap()
                                    dismiss()
                                }
                                .fontWeight(.semibold)
                                .accessibilityLabel("Close calendar")
                            }

                            if selectedDay != nil {
                                ToolbarItem(placement: .navigationBarLeading) {
                                    Button {
                                        HapticManager.shared.lightTap()
                                        withAnimation(Theme.Motion.snappy) { selectedDay = nil }
                                    } label: {
                                        // Title + symbol as one `Label` so
                                        // the system can use the title in
                                        // overflow / a Duo vertical bar.
                                        Label("Month", systemImage: "chevron.left")
                                            .labelStyle(.titleAndIcon)
                                            .font(.system(size: 14, weight: .semibold))
                                            .foregroundColor(.appPrimary)
                                    }
                                }
                            }
                        }
                }
            }
        }
        .onAppear {
            guard !hasAppeared else { return }
            hasAppeared = true
            // An owner-held selection outlives this view's month state
            // (List/Calendar toggle, size-class change); reopen on it.
            if let day = selectedDay,
               !calendar.isDate(day, equalTo: visibleMonth, toGranularity: .month) {
                visibleMonth = calendar.startOfMonth(for: day)
            }
            recompute()
            withAnimation(Theme.Motion.emphasized.delay(0.05)) {
                animateGridIn = true
            }
        }
        .onChange(of: visibleMonth) { _, _ in recompute() }
        .onChange(of: selectedDay) { _, _ in reportSelectedDayEntries() }
        .onChange(of: showsDayDetailInline) { _, _ in reportSelectedDayEntries() }
        .onReceive(viewModel.$expenses) { latest in recompute(using: latest) }
        .sheet(item: $editingExpense) { expense in
            AddExpenseView(
                viewModel: viewModel,
                title: expense.title,
                amount: viewModel.formattedAmount(expense.amount),
                date: expense.date,
                selectedCategory: expense.category,
                selectedCustomCategoryId: expense.customCategoryId,
                notes: expense.notes ?? "",
                tags: expense.tags ?? [],
                isRefund: expense.isRefund,
                paymentMethod: expense.paymentMethod,
                receiptImagePath: expense.receiptImagePath,
                isEditing: true,
                expenseId: expense.id,
                onSave: { title, amount, date, category, customCategoryId, notes, tags, isRefund, paymentMethod, receiptImagePath in
                    var updated = expense
                    updated.title = title
                    updated.amount = amount
                    updated.date = date
                    updated.category = category
                    updated.customCategoryId = customCategoryId
                    updated.notes = notes
                    updated.tags = tags
                    updated.isRefund = isRefund
                    updated.paymentMethod = paymentMethod
                    updated.receiptImagePath = receiptImagePath
                    viewModel.updateExpense(updated)
                }
            )
            .equatable()
            .environmentObject(categoryViewModel)
        }
    }

    /// Shared month-grid content used by both the legacy sheet
    /// presentation and the embedded Activity view mode.
    private var calendarContent: some View {
        ZStack {
            Color(uiColor: .systemBackground).ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: Theme.Spacing.lg) {
                    monthNavRow
                    weekdayHeader
                    monthGrid
                        .opacity(animateGridIn ? 1 : 0)
                        .animation(Theme.Motion.snappy, value: animateGridIn)

                    monthSummaryStrip

                    if showsDayDetailInline {
                        if let day = selectedDay {
                            dayDetailSection(for: day)
                                .transition(
                                    .move(edge: .bottom)
                                    .combined(with: .opacity)
                                )
                        } else {
                            calendarHintCard
                        }
                    }
                }
                .padding(.horizontal, Theme.Spacing.lg)
                .padding(.top, Theme.Spacing.sm)
                // Embedded in the Activity tab the content must clear
                // the floating/custom tab bar; as a sheet the smaller
                // inset is enough.
                .padding(.bottom, isEmbedded ? Theme.Spacing.scrollBottomClearance : Theme.Spacing.xxxl)
            }
        }
    }

    // MARK: - Month Nav

    private var monthNavRow: some View {
        HStack(spacing: Theme.Spacing.md) {
            Button {
                shiftMonth(by: -1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.appPrimary)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.appPrimary.opacity(0.1)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Previous month")

            Spacer(minLength: 0)

            Button {
                HapticManager.shared.lightTap()
                withAnimation(Theme.Motion.snappy) {
                    visibleMonth = calendar.startOfMonth(for: Date())
                    selectedDay = nil
                }
            } label: {
                VStack(spacing: 2) {
                    Text(Self.monthFormatter.string(from: visibleMonth))
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .foregroundColor(.primary)
                        .contentTransition(.numericText())
                    if !calendar.isDate(visibleMonth, equalTo: Date(), toGranularity: .month) {
                        Text("Tap to return to today")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                            .transition(.opacity)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(Self.monthFormatter.string(from: visibleMonth)). Tap to jump to current month")

            Spacer(minLength: 0)

            Button {
                shiftMonth(by: 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(canMoveForward ? .appPrimary : .secondary.opacity(0.4))
                    .frame(width: 36, height: 36)
                    .background(
                        Circle().fill(canMoveForward
                                      ? Color.appPrimary.opacity(0.1)
                                      : Color(.systemGray6))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Next month")
            .disabled(!canMoveForward)
        }
        .padding(.horizontal, Theme.Spacing.sm)
    }

    private var canMoveForward: Bool {
        let nowMonth = calendar.startOfMonth(for: Date())
        return visibleMonth < nowMonth
    }

    private func shiftMonth(by offset: Int) {
        guard let next = calendar.date(byAdding: .month, value: offset, to: visibleMonth) else { return }
        if offset > 0 {
            // Never allow stepping past the current month.
            let nowMonth = calendar.startOfMonth(for: Date())
            if next > nowMonth { return }
        }
        HapticManager.shared.selectionChanged()
        withAnimation(Theme.Motion.snappy) {
            visibleMonth = next
            selectedDay = nil
        }
    }

    // MARK: - Weekday header

    private var weekdayHeader: some View {
        let symbols = orderedWeekdaySymbols()
        return HStack(spacing: 0) {
            ForEach(symbols, id: \.self) { symbol in
                Text(symbol)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 2)
    }

    private func orderedWeekdaySymbols() -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols // ["S","M","T","W","T","F","S"]
        let firstIdx = calendar.firstWeekday - 1 // 1-indexed -> 0-indexed
        guard firstIdx >= 0, firstIdx < symbols.count else { return symbols }
        return Array(symbols[firstIdx...] + symbols[..<firstIdx])
    }

    // MARK: - Grid

    private var monthGrid: some View {
        let cells = monthCells()
        let columns: [GridItem] = Array(
            repeating: GridItem(.flexible(), spacing: Theme.Spacing.xs),
            count: 7
        )
        return LazyVGrid(columns: columns, spacing: Theme.Spacing.xs) {
            ForEach(cells.indices, id: \.self) { idx in
                let cell = cells[idx]
                if let date = cell {
                    dayCell(for: date)
                } else {
                    Color.clear
                        .frame(height: 56)
                }
            }
        }
        .padding(Theme.Spacing.sm)
        .cardSurface()
    }

    /// Builds an array of optional dates representing the month grid layout
    /// (with `nil` for leading / trailing padding cells). Always returns a
    /// multiple of 7.
    private func monthCells() -> [Date?] {
        let first = calendar.startOfMonth(for: visibleMonth)
        let weekdayOfFirst = calendar.component(.weekday, from: first) // 1 = Sunday
        let leading = (weekdayOfFirst - calendar.firstWeekday + 7) % 7
        let range = calendar.range(of: .day, in: .month, for: first) ?? 1..<31
        let dayCount = range.count

        var cells: [Date?] = Array(repeating: nil, count: leading)
        for offset in 0..<dayCount {
            if let date = calendar.date(byAdding: .day, value: offset, to: first) {
                cells.append(date)
            }
        }
        // Pad to a clean multiple of 7 so the grid doesn't shift height
        // between months (some months span 5 weeks, some 6).
        while cells.count % 7 != 0 { cells.append(nil) }
        if cells.count < 42 { // always show 6 rows for stable layout
            while cells.count < 42 { cells.append(nil) }
        }
        return cells
    }

    @ViewBuilder
    private func dayCell(for date: Date) -> some View {
        let key = calendar.startOfDay(for: date)
        let snapshot = monthAggregate.byDay[key]
        let isSelected = selectedDay.map { calendar.isDate($0, inSameDayAs: date) } ?? false
        let isToday = calendar.isDateInToday(date)
        let isFuture = date > Date()

        Button {
            guard !isFuture else { return }
            HapticManager.shared.selectionChanged()
            withAnimation(Theme.Motion.snappy) {
                if isSelected {
                    selectedDay = nil
                } else {
                    selectedDay = key
                }
            }
        } label: {
            VStack(spacing: 3) {
                Text(dayNumber(for: date))
                    .font(.system(size: 14, weight: isToday ? .bold : .semibold, design: .rounded))
                    .foregroundColor(dayNumberColor(isFuture: isFuture, isSelected: isSelected, isToday: isToday))

                dotRow(for: snapshot)

                // Seven columns on a phone cannot hold a scaled amount.
                // At accessibility sizes the digits clipped inside the
                // day cell. The day stays tappable, and the amount is
                // still spoken and shown in the day summary.
                if dynamicTypeSize.isAccessibilitySize {
                    EmptyView()
                } else if let amount = snapshot?.netTotal, amount > 0 {
                    Text(compactAmount(amount))
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundColor(amountColor(isSelected: isSelected))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Text(" ")
                        .font(.system(size: 9, weight: .semibold))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: dynamicTypeSize.isAccessibilitySize ? 72 : 56)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.chip - 2, style: .continuous)
                    .fill(cellBackground(isSelected: isSelected, isToday: isToday))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.chip - 2, style: .continuous)
                    .stroke(cellStroke(isSelected: isSelected, isToday: isToday),
                            lineWidth: isSelected ? 1.5 : 1)
            )
            .opacity(isFuture ? 0.35 : 1.0)
            .scaleEffect(isSelected ? 1.04 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .accessibilityLabel(accessibilityLabel(for: date, snapshot: snapshot))
    }

    private func dayNumber(for date: Date) -> String {
        let comp = calendar.component(.day, from: date)
        return "\(comp)"
    }

    private func dayNumberColor(isFuture: Bool, isSelected: Bool, isToday: Bool) -> Color {
        if isSelected { return .white }
        if isToday { return .appPrimary }
        return .primary
    }

    private func amountColor(isSelected: Bool) -> Color {
        isSelected ? .white.opacity(0.95) : .secondary
    }

    private func cellBackground(isSelected: Bool, isToday: Bool) -> Color {
        if isSelected { return .appPrimary }
        if isToday { return Color.appPrimary.opacity(0.10) }
        // v2: cells sit inside a white card-surface grid. A neutral
        // grey fill (the old tertiary-system colour) muddied them; an
        // almost-invisible primary tint reads as "tappable" without
        // adding noise.
        return Color.primary.opacity(0.025)
    }

    private func cellStroke(isSelected: Bool, isToday: Bool) -> Color {
        if isSelected { return Color.appPrimary }
        if isToday { return Color.appPrimary.opacity(0.5) }
        return Color.primary.opacity(0.04)
    }

    @ViewBuilder
    private func dotRow(for snapshot: DayAggregate?) -> some View {
        if let snap = snapshot, !snap.dotColors.isEmpty {
            HStack(spacing: 3) {
                ForEach(0..<snap.dotColors.count, id: \.self) { i in
                    Circle()
                        .fill(snap.dotColors[i])
                        .frame(width: 5, height: 5)
                }
            }
            .frame(height: 6)
        } else {
            Color.clear.frame(height: 6)
        }
    }

    /// Compact dollar formatting for a tiny calendar cell. Locale-aware via
    /// the view model's currency symbol; avoids decimals to keep the cell
    /// uncluttered.
    private func compactAmount(_ value: Double) -> String {
        let symbol = viewModel.selectedCurrency.symbol
        let abs = Swift.abs(value)
        if abs >= 1_000_000 {
            return "\(symbol)\(String(format: "%.1f", abs / 1_000_000))M"
        }
        if abs >= 1_000 {
            return "\(symbol)\(String(format: "%.1f", abs / 1_000))k"
        }
        return "\(symbol)\(Int(abs.rounded()))"
    }

    private func accessibilityLabel(for date: Date, snapshot: DayAggregate?) -> String {
        let dayString = Self.dayFormatter.string(from: date)
        guard let snap = snapshot, snap.netTotal > 0 else {
            return "\(dayString), no expenses"
        }
        let amount = viewModel.formattedAmount(snap.netTotal)
        return "\(dayString), \(snap.transactionCount) transaction\(snap.transactionCount == 1 ? "" : "s"), total \(amount)"
    }

    // MARK: - Month summary strip

    private var monthSummaryStrip: some View {
        HStack(spacing: Theme.Spacing.sm) {
            summaryPill(
                icon: "creditcard.fill",
                value: viewModel.formattedAmount(monthAggregate.netTotal),
                label: "Spent"
            )
            summaryPill(
                icon: "chart.bar.fill",
                value: "\(monthAggregate.transactionCount)",
                label: "Entries"
            )
            summaryPill(
                icon: "calendar",
                value: "\(monthAggregate.activeDays)",
                label: "Days"
            )
            .accessibilityLabel("\(monthAggregate.activeDays) days with spending")
        }
    }

    private func summaryPill(icon: String, value: String, label: String) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.appPrimary)
                Text(label)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.secondary)
                    .textCase(.uppercase)
                    .kerning(0.4)
            }
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Spacing.sm + 2)
        .padding(.horizontal, Theme.Spacing.sm)
        .cardSurface()
    }

    // MARK: - Day detail

    private var calendarHintCard: some View {
        VStack(spacing: Theme.Spacing.xs + 2) {
            Image(systemName: "hand.tap.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundColor(.appPrimary.opacity(0.7))
            Text("Pick a day to view its expenses")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.primary)
            Text("Dots show category mix · amount shows net spend")
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Spacing.lg)
        .padding(.horizontal, Theme.Spacing.lg)
        .cardSurface(fill: Color.appPrimary.opacity(0.06))
    }

    private func dayDetailSection(for day: Date) -> some View {
        // PERF: dictionary lookup into the month aggregate that the
        // detached aggregation pass already built. This used to
        // filter + sort the **entire** expenses array on the main
        // thread (with `calendar.isDate(_:inSameDayAs:)` per element)
        // on every body evaluation while a day was selected — a
        // 10–30ms main-thread scan per render at 50k rows.
        let entries = monthAggregate.byDay[calendar.startOfDay(for: day)]?.entries ?? []

        return CalendarDayDetail(day: day, entries: entries) { expense in
            editingExpense = expense
        }
        .padding(.top, Theme.Spacing.sm)
    }

    /// Pushes the selected day's entries to the owner (side-pane mode).
    /// Dictionary lookup into the aggregate — never a full-array scan.
    private func reportSelectedDayEntries() {
        guard let onSelectedDayEntries else { return }
        guard let day = selectedDay else {
            onSelectedDayEntries([])
            return
        }
        onSelectedDayEntries(monthAggregate.byDay[calendar.startOfDay(for: day)]?.entries ?? [])
    }

    // MARK: - Aggregation

    /// Per-day aggregation that backs the calendar cells and the day
    /// drill-down: the resolved dot colors (already category-mapped),
    /// the net total, the transaction count, and the day's expenses
    /// (date-descending) so `dayDetailSection` is a dictionary lookup
    /// instead of a full-array scan. Memory stays bounded — only the
    /// visible month's expenses are retained.
    private struct DayAggregate {
        let netTotal: Double
        let transactionCount: Int
        let dotColors: [Color]
        let entries: [Expense]
    }

    private struct MonthAggregate {
        let monthStart: Date
        let byDay: [Date: DayAggregate]
        let netTotal: Double
        let transactionCount: Int
        let activeDays: Int

        static let empty = MonthAggregate(
            monthStart: .distantPast,
            byDay: [:],
            netTotal: 0,
            transactionCount: 0,
            activeDays: 0
        )
    }

    /// `using` must be passed from `$expenses` sinks: `@Published` emits
    /// in `willSet`, so `viewModel.expenses` still holds the old array.
    private func recompute(using latest: [Expense]? = nil) {
        aggregationTask?.cancel()
        let monthStart = visibleMonth
        let calendar = self.calendar
        let expenses = latest ?? viewModel.expenses
        // Snapshot the custom-category map so the detached task doesn't touch
        // an `@MainActor` property mid-flight.
        let customColors: [UUID: String] = Dictionary(
            uniqueKeysWithValues: categoryViewModel.customCategories.map { ($0.id, $0.colorName) }
        )

        aggregationTask = Task.detached(priority: .userInitiated) { [calendar] in
            guard !Task.isCancelled else { return }
            guard let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart) else { return }

            // Bucket expenses by start-of-day; only consider this month.
            var amountsByDay: [Date: Double] = [:]
            var countsByDay: [Date: Int] = [:]
            var entriesByDay: [Date: [Expense]] = [:]
            // Per-day per-category amount → used to pick the "top 3"
            // categories for the dot row.
            var perDayCatTotals: [Date: [String: Double]] = [:]

            for expense in expenses {
                guard expense.date >= monthStart, expense.date < monthEnd else { continue }
                guard expense.amount.isFinite else { continue }
                let day = calendar.startOfDay(for: expense.date)
                let signed = expense.personalSignedAmount
                amountsByDay[day, default: 0] += signed
                countsByDay[day, default: 0] += 1
                entriesByDay[day, default: []].append(expense)

                let key: String = {
                    if expense.category == .custom, let id = expense.customCategoryId {
                        return "custom:\(id.uuidString)"
                    }
                    return "default:\(expense.category.rawValue)"
                }()
                perDayCatTotals[day, default: [:]][key, default: 0] += Swift.abs(signed)
            }

            var byDay: [Date: DayAggregate] = [:]
            for (day, total) in amountsByDay {
                let count = countsByDay[day] ?? 0
                let topKeys = (perDayCatTotals[day] ?? [:])
                    .sorted { $0.value > $1.value }
                    .prefix(3)
                    .map { $0.key }
                let dotColors: [Color] = topKeys.map { key in
                    Self.colorForKey(key, customColors: customColors)
                }
                byDay[day] = DayAggregate(
                    netTotal: total,
                    transactionCount: count,
                    dotColors: dotColors,
                    entries: (entriesByDay[day] ?? []).sorted { $0.date > $1.date }
                )
            }

            let net = amountsByDay.values.reduce(0, +)
            let count = countsByDay.values.reduce(0, +)
            let active = amountsByDay.keys.count

            let aggregate = MonthAggregate(
                monthStart: monthStart,
                byDay: byDay,
                netTotal: net,
                transactionCount: count,
                activeDays: active
            )

            guard !Task.isCancelled else { return }
            await MainActor.run {
                self.monthAggregate = aggregate
                self.reportSelectedDayEntries()
            }
        }
    }

    /// Resolves a per-expense category key (default-or-custom) into the
    /// concrete dot color. `nonisolated` so the detached recompute task
    /// can call it without hopping back to the main actor.
    nonisolated private static func colorForKey(_ key: String, customColors: [UUID: String]) -> Color {
        if key.hasPrefix("custom:") {
            let suffix = String(key.dropFirst("custom:".count))
            if let id = UUID(uuidString: suffix), let name = customColors[id] {
                return Color.forCategory(name)
            }
            return .appPrimary
        }
        if key.hasPrefix("default:") {
            let suffix = String(key.dropFirst("default:".count))
            if let cat = Expense.Category(rawValue: suffix) {
                return Color.forCategory(cat.color)
            }
        }
        return .appPrimary
    }
}

// MARK: - Day detail

/// One day's expenses: header (date, count, net) and the bare rows in a
/// single card — the same treatment as Activity's day groups. Shared by
/// the calendar's inline drill-down (compact width) and Activity's
/// detail pane (regular width), so both modes look identical.
struct CalendarDayDetail: View {
    @EnvironmentObject var viewModel: ExpenseViewModel
    @EnvironmentObject var categoryViewModel: CategoryViewModel

    let day: Date
    let entries: [Expense]
    let onSelect: (Expense) -> Void

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEE, MMM d")
        return f
    }()

    var body: some View {
        let net = entries.netTotal()

        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.dayFormatter.string(from: day))
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                        .accessibilityAddTraits(.isHeader)
                    Text("\(entries.count) entr\(entries.count == 1 ? "y" : "ies") · net \(viewModel.formattedAmount(net))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.secondary)
                }
                Spacer(minLength: 0)
            }

            if entries.isEmpty {
                emptyDayState
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { idx, expense in
                        Button {
                            HapticManager.shared.lightTap()
                            onSelect(expense)
                        } label: {
                            ExpenseCard(
                                expense: expense,
                                viewModel: viewModel,
                                categoryViewModel: categoryViewModel,
                                style: .bare
                            )
                            .equatable()
                        }
                        .buttonStyle(.plain)
                        .hoverEffect(.highlight)

                        if idx < entries.count - 1 {
                            Divider()
                                .padding(.leading, Theme.Spacing.xxl + 26)
                                .opacity(0.4)
                        }
                    }
                }
                .cardSurface()
            }
        }
    }

    private var emptyDayState: some View {
        HStack(spacing: Theme.Spacing.sm) {
            Image(systemName: "leaf.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.green)
            Text("No expenses logged")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.primary)
            Spacer(minLength: 0)
            Text("No-spend day")
                .font(.system(size: 11, weight: .bold, design: .rounded))
                .foregroundColor(.green)
                .padding(.horizontal, Theme.Spacing.sm)
                .padding(.vertical, 3)
                .background(Capsule().fill(Color.green.opacity(0.15)))
        }
        .padding(.horizontal, Theme.Spacing.lg)
        .padding(.vertical, Theme.Spacing.md)
        .cardSurface()
    }
}

// MARK: - Calendar helpers

private extension Calendar {
    /// Returns the first instant of the month containing `date`.
    func startOfMonth(for date: Date) -> Date {
        let comps = dateComponents([.year, .month], from: date)
        return self.date(from: comps) ?? date
    }
}
