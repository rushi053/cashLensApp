import SwiftUI
import UIKit

struct SplitsHomeView: View {
    @EnvironmentObject var viewModel: ExpenseViewModel
    @EnvironmentObject var proManager: ProManager
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.dismiss) private var dismiss

    @State private var segment = 0
    @State private var selectedPersonID: UUID?
    @State private var showingAddPerson = false
    @State private var showingAddExpense = false
    @State private var showingNewTrip = false
    @State private var showingTripPaywall = false
    @State private var showArchived = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(
                eyebrow: "Manage",
                title: SplitStrings.splitsTitle,
                subtitle: headerSubtitle,
                escapeClosesSheet: !showingAddPerson && !showingAddExpense && !showingNewTrip,
                onClose: { dismiss() }
            ) {
                addButton
            }

            if horizontalSizeClass == .regular {
                HStack(spacing: 0) {
                    peopleScroll
                    Divider()
                    detailPane
                }
            } else {
                peopleScroll
            }
        }
        .background(Color.systemBackground)
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showingAddPerson) {
            AddPersonSheet(viewModel: viewModel) { _ in }
        }
        .sheet(isPresented: $showingAddExpense) {
            AddExpenseView(viewModel: viewModel)
        }
        .sheet(isPresented: $showingNewTrip) {
            TripEditorSheet(existing: nil)
        }
        .sheet(isPresented: $showingTripPaywall) {
            PaywallView(context: .trips)
        }
        .sheet(isPresented: Binding(
            get: { horizontalSizeClass != .regular && selectedPersonID != nil },
            set: { if !$0 { selectedPersonID = nil } }
        )) {
            if let selectedPersonID {
                PersonDetailView(personID: selectedPersonID, embedded: false)
            }
        }
    }

    private var headerSubtitle: String? {
        let owed = SplitBalances.owedToYou(in: viewModel.splitSnapshot, digits: viewModel.splitDigits)
        guard owed > 0 else { return SplitStrings.manageSplitsSubtitle }
        return "\(viewModel.formattedMinor(owed)) owed to you"
    }

    private var addButton: some View {
        Button {
            HapticManager.shared.lightTap()
            if segment == 1 {
                if SplitAccess.canCreateTrip(isPro: proManager.isPro) {
                    showingNewTrip = true
                } else {
                    showingTripPaywall = true
                }
            } else {
                showingAddPerson = true
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.white)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.appPrimary))
        }
        .buttonStyle(ScaleButtonStyle())
        .accessibilityLabel(segment == 1 ? SplitStrings.tripNew : SplitStrings.addPerson)
    }

    private var peopleScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                summaryCard
                HStack(spacing: Theme.Spacing.sm) {
                    PillChip(title: SplitStrings.peopleSegment, isSelected: segment == 0) { segment = 0 }
                    PillChip(title: SplitStrings.tripsSegment, isSelected: segment == 1) { segment = 1 }
                }
                if segment == 1 {
                    if !SplitAccess.canCreateTrip(isPro: proManager.isPro) {
                        tripsLockedRow
                    }
                    TripsSection(
                        canCreate: SplitAccess.canCreateTrip(isPro: proManager.isPro),
                        onCreate: { showingNewTrip = true }
                    )
                } else if viewModel.people.filter({ $0.mergedIntoID == nil }).isEmpty {
                    EmptyStatePanel(
                        icon: "person.2",
                        title: SplitStrings.emptyTitle,
                        message: SplitStrings.emptyBody
                    ) {
                        PrimaryGradientButton(title: SplitStrings.emptyCTA, icon: "plus.circle.fill", width: .hug) {
                            showingAddExpense = true
                        }
                    }
                } else {
                    peopleCards
                }
                Text(SplitStrings.privacyNote)
                    .font(Theme.Typography.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Theme.Spacing.xxl)
            .padding(.top, Theme.Spacing.xl)
            .padding(.bottom, Theme.Spacing.xxxl)
        }
    }

    @ViewBuilder
    private var detailPane: some View {
        if segment == 0, let selectedPersonID {
            PersonDetailView(personID: selectedPersonID, embedded: true)
        } else {
            Text(SplitStrings.splitsTitle)
                .font(Theme.Typography.caption)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var tripsLockedRow: some View {
        Button {
            HapticManager.shared.lightTap()
            showingTripPaywall = true
        } label: {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(SplitStrings.tripsLocked)
                    .font(Theme.Typography.rowTitle)
                    .foregroundColor(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Upgrade to Pro")
                    .font(Theme.Typography.caption.weight(.semibold))
                    .foregroundColor(.appPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(Theme.Spacing.lg)
            .cardSurface()
        }
        .buttonStyle(.plain)
        .accessibilityLabel(SplitStrings.tripsLocked)
        .accessibilityHint("Upgrade to Pro")
    }

    private var summaryCard: some View {
        let owed = SplitBalances.owedToYou(in: viewModel.splitSnapshot, digits: viewModel.splitDigits)
        let owe = SplitBalances.youOwe(in: viewModel.splitSnapshot, digits: viewModel.splitDigits)
        return VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            // Side by side, a large accessibility size truncates ₹1,600.00 to ₹1,6….
            let tiles = Group {
                summaryTile(title: SplitStrings.owedToYou, amount: viewModel.formattedMinor(owed), color: Theme.Colors.owed)
                summaryTile(title: SplitStrings.youOwe, amount: viewModel.formattedMinor(owe), color: Theme.Colors.owe)
            }
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Theme.Spacing.md) { tiles }
            } else {
                HStack(spacing: Theme.Spacing.md) { tiles }
            }
            if owed == 0 && owe == 0 && !viewModel.people.isEmpty {
                Text(SplitStrings.allSettled)
                    .font(Theme.Typography.rowTitle)
                    .foregroundColor(.secondary)
            }
        }
        .padding(Theme.Spacing.lg)
        .cardSurface()
    }

    private func summaryTile(title: String, amount: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(title)
                .font(Theme.Typography.caption.weight(.semibold))
                .foregroundColor(.secondary)
            Text(amount)
                .font(Theme.Typography.numeric)
                .foregroundColor(color)
                .monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var rankedPeople: [(Person, Int64)] {
        viewModel.people
            .filter { !$0.isArchived && $0.mergedIntoID == nil }
            .map { ($0, viewModel.balanceMinor(for: $0.id)) }
            .sorted { abs($0.1) > abs($1.1) }
    }

    private var peopleCards: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            personGroup(rankedPeople.filter { $0.1 != 0 })
            if rankedPeople.contains(where: { $0.1 == 0 }) {
                Text(SplitStrings.settled)
                    .font(Theme.Typography.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                personGroup(rankedPeople.filter { $0.1 == 0 })
            }
            let archived = viewModel.people.filter { $0.isArchived && $0.mergedIntoID == nil }
            if !archived.isEmpty {
                Button {
                    showArchived.toggle()
                } label: {
                    Text(SplitStrings.archived)
                        .font(Theme.Typography.rowTitle)
                        .foregroundColor(.appPrimary)
                }
                if showArchived {
                    personGroup(archived.map { ($0, viewModel.balanceMinor(for: $0.id)) })
                }
            }
        }
    }

    private func personGroup(_ rows: [(Person, Int64)]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows, id: \.0.id) { person, balance in
                personRow(person, balance: balance)
                if person.id != rows.last?.0.id {
                    Divider().padding(.leading, 56)
                }
            }
        }
        .cardSurface()
    }

    @ViewBuilder
    private func personRow(_ person: Person, balance: Int64) -> some View {
        let label = balanceLabel(person, balance)
        Button {
            selectedPersonID = person.id
        } label: {
            HStack(spacing: Theme.Spacing.md) {
                PersonAvatar(name: person.name, colorIndex: person.colorIndex)
                VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                    Text(person.name)
                        .font(Theme.Typography.rowTitle)
                        .foregroundColor(.primary)
                    Text(label)
                        .font(Theme.Typography.caption)
                        .foregroundColor(balance > 0 ? Theme.Colors.owed : balance < 0 ? Theme.Colors.owe : .secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.tertiaryLabel)
            }
            .padding(Theme.Spacing.lg)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func balanceLabel(_ person: Person, _ balance: Int64) -> String {
        if balance > 0 { return SplitStrings.owesYou(name: person.name, amount: viewModel.formattedMinor(balance)) }
        if balance < 0 { return SplitStrings.youOwe(name: person.name, amount: viewModel.formattedMinor(balance)) }
        return SplitStrings.settled
    }
}

struct PersonDetailView: View {
    @EnvironmentObject var viewModel: ExpenseViewModel
    @Environment(\.dismiss) private var dismiss
    let personID: UUID
    var embedded: Bool = false

    @State private var showingRename = false
    @State private var renameText = ""
    @State private var showingMerge = false
    @State private var showingDelete = false
    @State private var showingSettle = false
    @State private var showingRemind = false
    @State private var undoSettlement: Settlement?

    private var person: Person? { viewModel.people.first { $0.id == personID } }
    private var balance: Int64 { viewModel.balanceMinor(for: personID) }

    var body: some View {
        VStack(spacing: 0) {
            if !embedded {
                SheetHeader(title: person?.name ?? SplitStrings.splitsTitle, onClose: { dismiss() }) {
                    menuButton
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    if let person {
                        headerCard(person)
                        historyCard
                    }
                }
                .padding(.horizontal, Theme.Spacing.xxl)
                .padding(.top, Theme.Spacing.xl)
                .padding(.bottom, Theme.Spacing.xxxl)
            }
            if let undoSettlement {
                undoBar(undoSettlement)
            }
        }
        .background(Color.systemBackground)
        .presentationDragIndicator(.visible)
        .alert(SplitStrings.rename, isPresented: $showingRename) {
            TextField(SplitStrings.namePlaceholder, text: $renameText)
            Button(SplitStrings.save) { viewModel.renamePerson(personID, to: renameText) }
            Button(SplitStrings.cancel, role: .cancel) {}
        }
        .sheet(isPresented: $showingMerge) {
            mergeSheet
        }
        .confirmationDialog(deleteMessage, isPresented: $showingDelete, titleVisibility: .visible) {
            if balance != 0 {
                Button(SplitStrings.deleteSettle) { showingSettle = true }
            }
            Button(SplitStrings.deleteArchive) { viewModel.setPersonArchived(personID, archived: true) }
            Button(SplitStrings.deleteAnyway, role: .destructive) { viewModel.deletePersonAnyway(personID) }
            Button(SplitStrings.cancel, role: .cancel) {}
        } message: {
            if balance != 0 {
                Text(SplitStrings.deleteEffect(viewModel.formattedMinor(shareAtRisk)))
            }
        }
        .sheet(isPresented: $showingSettle) {
            SettleUpSheet(personID: personID) { recorded in
                undoSettlement = recorded
                Task {
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    if undoSettlement?.id == recorded.id { undoSettlement = nil }
                }
            }
        }
        .sheet(isPresented: $showingRemind) {
            ReminderSheet(personID: personID)
        }
    }

    private var menuButton: some View {
        Menu {
            Button(SplitStrings.rename) {
                renameText = person?.name ?? ""
                showingRename = true
            }
            Button(SplitStrings.merge) { showingMerge = true }
            if person?.isArchived == true {
                Button(SplitStrings.restore) { viewModel.setPersonArchived(personID, archived: false) }
            } else {
                Button(SplitStrings.deleteArchive) { showingDelete = true }
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.appPrimary)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.chipFill))
        }
    }

    private func headerCard(_ person: Person) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            HStack(spacing: Theme.Spacing.md) {
                PersonAvatar(name: person.name, colorIndex: person.colorIndex, size: 52)
                VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                    Text(person.name).font(Theme.Typography.sectionTitle)
                    Text(balanceLine(person))
                        .font(Theme.Typography.rowTitle)
                        .foregroundColor(balance == 0 ? .secondary : balance > 0 ? Theme.Colors.owed : Theme.Colors.owe)
                }
                Spacer()
                if embedded { menuButton }
            }
            PrimaryGradientButton(title: SplitStrings.settleTitle, width: .expanded) {
                showingSettle = true
            }
            if balance > 0 {
                Button(SplitStrings.remindButton) { showingRemind = true }
                    .font(Theme.Typography.rowTitle)
                    .foregroundColor(.appPrimary)
            }
            if let reminded = person.lastRemindedAt {
                Text(SplitStrings.reminded(reminded.formatted(date: .abbreviated, time: .omitted)))
                    .font(Theme.Typography.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(Theme.Spacing.lg)
        .cardSurface()
        .accessibilityElement(children: .contain)
    }

    private var historyCard: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.md) {
            Text(SplitStrings.history)
                .font(Theme.Typography.sectionTitle)
            let rows = history
            if rows.isEmpty {
                Text(SplitStrings.noHistory)
                    .font(Theme.Typography.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(rows) { row in
                    VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                        Text(row.title).font(Theme.Typography.rowTitle)
                        Text(row.subtitle)
                            .font(Theme.Typography.caption)
                            .foregroundColor(.secondary)
                        Text(row.date, format: .dateTime.day().month(.abbreviated).year())
                            .font(Theme.Typography.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, Theme.Spacing.xs)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.lg)
        .cardSurface()
    }

    private var mergeSheet: some View {
        VStack(spacing: 0) {
            SheetHeader(title: SplitStrings.merge, onClose: { showingMerge = false }) {
                SheetHeaderSpacer()
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(viewModel.people.filter { $0.id != personID && !$0.isArchived }) { other in
                        Button(other.name) {
                            viewModel.mergePerson(personID, into: other.id)
                            showingMerge = false
                        }
                        .font(Theme.Typography.rowTitle)
                        .foregroundColor(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(Theme.Spacing.lg)
                    }
                }
                .cardSurface()
                .padding(Theme.Spacing.xxl)
            }
        }
        .background(Color.systemBackground)
    }

    private func undoBar(_ settlement: Settlement) -> some View {
        HStack {
            Text(SplitStrings.settleUndo)
                .font(Theme.Typography.rowTitle)
            Spacer()
            Button(SplitStrings.settleUndo.components(separatedBy: "·").last?.trimmingCharacters(in: .whitespaces) ?? "Undo") {
                viewModel.deleteSettlement(settlement.id)
                undoSettlement = nil
            }
            .font(Theme.Typography.rowTitle)
            .foregroundColor(.appPrimary)
        }
        .padding(Theme.Spacing.lg)
        .background(Color.secondarySystemBackground)
    }

    private var shareAtRisk: Int64 {
        viewModel.splitShares.filter { $0.personID == personID }.reduce(0) { $0 + $1.amountMinor }
    }

    private var deleteMessage: String {
        guard let person else { return "" }
        if balance > 0 { return SplitStrings.deleteOpenOwes(name: person.name, amount: viewModel.formattedMinor(balance)) }
        if balance < 0 { return SplitStrings.deleteOpenYouOwe(name: person.name, amount: viewModel.formattedMinor(balance)) }
        return person.name
    }

    private func balanceLine(_ person: Person) -> String {
        if balance > 0 { return SplitStrings.owesYou(name: person.name, amount: viewModel.formattedMinor(balance)) }
        if balance < 0 { return SplitStrings.youOwe(name: person.name, amount: viewModel.formattedMinor(balance)) }
        return SplitStrings.settled
    }

    private struct HistoryRow: Identifiable {
        var id: String
        var title: String
        var subtitle: String
        var date: Date
    }

    private var history: [HistoryRow] {
        var rows: [HistoryRow] = []
        for expense in viewModel.expenses where expense.splitMode != nil {
            let shares = viewModel.shares(for: expense.id)
            guard shares.contains(where: { $0.personID == personID }) || expense.splitPayerPersonID == personID else { continue }
            let their = shares.first { $0.personID == personID }?.amountMinor ?? 0
            let subtitle: String
            if expense.splitPayerPersonID == personID {
                subtitle = SplitStrings.historyFriendPaid(name: viewModel.personName(personID), share: viewModel.formattedMinor(expense.splitYourShareMinor ?? 0))
            } else if expense.splitPayerPersonID == nil {
                subtitle = SplitStrings.historyYouPaid(
                    amount: viewModel.formattedAmount(expense.amount),
                    name: viewModel.personName(personID),
                    share: viewModel.formattedMinor(their)
                )
            } else {
                subtitle = SplitStrings.personPaid(
                    name: viewModel.personName(expense.splitPayerPersonID),
                    amount: viewModel.formattedAmount(expense.amount)
                )
            }
            rows.append(HistoryRow(id: expense.id.uuidString, title: expense.title, subtitle: subtitle, date: expense.date))
        }
        for settlement in viewModel.settlements where settlement.fromPersonID == personID || settlement.toPersonID == personID {
            rows.append(HistoryRow(
                id: settlement.id.uuidString,
                title: SplitStrings.settlementLine(
                    from: viewModel.personName(settlement.fromPersonID),
                    to: viewModel.personName(settlement.toPersonID),
                    amount: viewModel.formattedMinor(settlement.amountMinor)
                ),
                subtitle: settlement.note ?? "",
                date: settlement.date
            ))
        }
        return rows.sorted { $0.date > $1.date }
    }
}

struct SettleUpSheet: View {
    @EnvironmentObject var viewModel: ExpenseViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let personID: UUID
    var groupID: UUID? = nil
    var onRecorded: (Settlement) -> Void = { _ in }

    @State private var theyPaidYou = true
    @State private var amountText = ""
    @State private var date = Date()
    @State private var note = ""

    private var personName: String { viewModel.personName(personID) }
    private var balance: Int64 { viewModel.balanceMinor(for: personID) }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: SplitStrings.settleTitle, onClose: { dismiss() }) {
                Button(SplitStrings.save) { save() }
                    .font(Theme.Typography.rowTitle)
                    .foregroundColor(.appPrimary)
                    .disabled(parsedMinor <= 0)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    HStack(spacing: Theme.Spacing.lg) {
                        PersonAvatar(name: theyPaidYou ? personName : SplitStrings.you, size: 44)
                        Image(systemName: "arrow.right")
                            .foregroundColor(.appPrimary)
                        PersonAvatar(name: theyPaidYou ? SplitStrings.you : personName, size: 44)
                    }
                    .frame(maxWidth: .infinity)
                    Text(theyPaidYou ? SplitStrings.paidYou(personName) : SplitStrings.youPaid(personName))
                        .font(Theme.Typography.sectionTitle)
                        .frame(maxWidth: .infinity)
                    Button(SplitStrings.swapDirection) {
                        theyPaidYou.toggle()
                    }
                    .font(Theme.Typography.rowTitle)
                    .foregroundColor(.appPrimary)
                    .frame(maxWidth: .infinity)

                    TextField(SplitStrings.amount, text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(Theme.Typography.numeric)
                        .padding(Theme.Spacing.md)
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous).fill(Color.chipFill))
                        .accessibilityLabel(SplitStrings.amount)

                    if overMinor > 0 {
                        Text(overNote)
                            .font(Theme.Typography.caption)
                            .foregroundColor(Theme.Colors.owe)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    // Side by side, an accessibility size wraps "Date" into
                    // one letter per line beside the compact date control.
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                            Text(SplitStrings.date)
                                .font(Theme.Typography.rowTitle)
                            DatePicker(SplitStrings.date, selection: $date, displayedComponents: .date)
                                .labelsHidden()
                                .font(Theme.Typography.rowTitle)
                        }
                    } else {
                        DatePicker(SplitStrings.date, selection: $date, displayedComponents: .date)
                            .font(Theme.Typography.rowTitle)
                    }
                    TextField(SplitStrings.note, text: $note)
                        .font(Theme.Typography.rowTitle)
                        .padding(Theme.Spacing.md)
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous).fill(Color.chipFill))
                        .accessibilityLabel(SplitStrings.note)
                }
                .padding(Theme.Spacing.xxl)
            }
        }
        .background(Color.systemBackground)
        .accessibilityAddTraits(.isModal)
        .presentationDragIndicator(.visible)
        .onAppear {
            theyPaidYou = balance >= 0
            let open = abs(balance)
            if open > 0 {
                amountText = String(format: "%.\(viewModel.splitDigits)f", SplitMath.amount(fromMinor: open, digits: viewModel.splitDigits))
            }
        }
    }

    private var parsedMinor: Int64 {
        guard let value = Double(amountText.replacingOccurrences(of: ",", with: ".")), value > 0 else { return 0 }
        return SplitMath.minorUnits(value, digits: viewModel.splitDigits)
    }

    private var overMinor: Int64 {
        let open = abs(balance)
        guard open > 0, parsedMinor > open else { return 0 }
        let sameDirection = (balance > 0 && theyPaidYou) || (balance < 0 && !theyPaidYou)
        return sameDirection ? parsedMinor - open : 0
    }

    private var overNote: String {
        let extra = viewModel.formattedMinor(overMinor)
        if balance > 0 {
            return SplitStrings.settleOver(amount: extra, name: personName, over: extra)
        }
        return SplitStrings.settleOverYouOwe(amount: extra, name: personName, over: extra)
    }

    private func save() {
        let settlement = Settlement(
            fromPersonID: theyPaidYou ? personID : nil,
            toPersonID: theyPaidYou ? nil : personID,
            amountMinor: parsedMinor,
            date: date,
            note: note.isEmpty ? nil : note,
            groupID: groupID
        )
        viewModel.recordSettlement(settlement)
        HapticManager.shared.success()
        onRecorded(settlement)
        dismiss()
    }
}

struct ReminderSheet: View {
    @EnvironmentObject var viewModel: ExpenseViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let personID: UUID

    @State private var message = ""
    @State private var includeUPI = false
    @State private var upiDraft = ""
    @State private var showingShare = false

    private var person: Person? { viewModel.people.first { $0.id == personID } }
    private var balance: Int64 { max(0, viewModel.balanceMinor(for: personID)) }
    private var savedUPI: String? { UserDefaults.standard.string(forKey: UserDefaultsKeys.myUPIID) }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: SplitStrings.remindTitle, onClose: { dismiss() }) {
                Button(SplitStrings.remindShare) { showingShare = true }
                    .font(Theme.Typography.rowTitle)
                    .foregroundColor(.appPrimary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    // A fixed height cuts the draft mid-line once the text
                    // reaches an accessibility size. The hidden copy sizes
                    // the box to the whole message, and the sheet scrolls.
                    ZStack(alignment: .topLeading) {
                        Text(message.isEmpty ? " " : message)
                            .font(Theme.Typography.rowTitle)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .opacity(0)
                            .accessibilityHidden(true)
                        TextEditor(text: $message)
                            .font(Theme.Typography.rowTitle)
                            .scrollContentBackground(.hidden)
                            .scrollDisabled(true)
                    }
                    .frame(minHeight: dynamicTypeSize.isAccessibilitySize ? 320 : 140)
                    .padding(Theme.Spacing.sm)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous).fill(Color.chipFill))

                    if viewModel.selectedCurrency == .inr {
                        Toggle(SplitStrings.remindUPIToggle, isOn: $includeUPI)
                            .font(Theme.Typography.rowTitle)
                            .tint(.appPrimary)
                            .disabled(!SplitUPI.isEligible(currencyCode: "INR", upiID: savedUPI, personOwesYou: balance > 0, amountMinor: balance))
                        if savedUPI == nil {
                            TextField(SplitStrings.upiPlaceholder, text: $upiDraft)
                                .font(Theme.Typography.rowTitle)
                                .textInputAutocapitalization(.never)
                                .padding(Theme.Spacing.md)
                                .background(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous).fill(Color.chipFill))
                            Button(SplitStrings.remindUPISetup) {
                                if SplitUPI.isValidID(upiDraft) {
                                    UserDefaults.standard.set(upiDraft, forKey: UserDefaultsKeys.myUPIID)
                                }
                            }
                            .font(Theme.Typography.rowTitle)
                            .foregroundColor(.appPrimary)
                        }
                        Text(SplitStrings.remindUPINote)
                            .font(Theme.Typography.caption)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Button(SplitStrings.markReminded) {
                        viewModel.markReminded(personID)
                    }
                    .font(Theme.Typography.rowTitle)
                    .foregroundColor(.appPrimary)

                    Text(SplitStrings.remindFooter)
                        .font(Theme.Typography.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(Theme.Spacing.xxl)
            }
        }
        .background(Color.systemBackground)
        .presentationDragIndicator(.visible)
        .onAppear { message = defaultMessage }
        .sheet(isPresented: $showingShare) {
            ShareSheet(items: [shareText])
        }
    }

    private var defaultMessage: String {
        let name = person?.name ?? ""
        let latest = viewModel.expenses.first { expense in
            expense.splitMode != nil && viewModel.shares(for: expense.id).contains { $0.personID == personID }
        }
        let title = latest?.title ?? SplitStrings.splitsTitle
        let date = (latest?.date ?? Date()).formatted(date: .abbreviated, time: .omitted)
        let share = latest.flatMap { expense in
            viewModel.shares(for: expense.id).first { $0.personID == personID }?.amountMinor
        } ?? balance
        return SplitStrings.reminderMessage(
            name: name,
            title: title,
            date: date,
            amount: viewModel.formattedMinor(share),
            balance: viewModel.formattedMinor(balance)
        )
    }

    private var shareText: String {
        var text = message
        if includeUPI, let vpa = savedUPI,
           let link = SplitUPI.payLink(vpa: vpa, name: viewModel.userName, amountMinor: balance, note: person?.name) {
            text += "\n" + link
        }
        return text
    }
}

struct TripsSection: View {
    @EnvironmentObject var viewModel: ExpenseViewModel
    var canCreate: Bool = true
    var onCreate: () -> Void
    @State private var selected: SplitGroup?

    var body: some View {
        let active = viewModel.splitGroups.filter { !$0.isArchived }
        let archived = viewModel.splitGroups.filter(\.isArchived)
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            if active.isEmpty && archived.isEmpty {
                if canCreate {
                    EmptyStatePanel(icon: "suitcase", title: SplitStrings.noTripsTitle, message: SplitStrings.noTripsBody) {
                        PrimaryGradientButton(title: SplitStrings.tripNew, icon: "plus.circle.fill", width: .hug, action: onCreate)
                    }
                }
            } else {
                tripList(active)
                if !archived.isEmpty {
                    Text(SplitStrings.archivedTrips)
                        .font(Theme.Typography.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    tripList(archived)
                }
            }
        }
        .sheet(item: $selected) { group in
            TripDetailView(groupID: group.id)
        }
    }

    private func tripList(_ groups: [SplitGroup]) -> some View {
        VStack(spacing: 0) {
            ForEach(groups) { group in
                Button { selected = group } label: {
                    HStack(spacing: Theme.Spacing.md) {
                        Text(group.emoji ?? "🧳")
                            .font(Theme.Typography.sectionTitle)
                        VStack(alignment: .leading, spacing: Theme.Spacing.xxs) {
                            Text(group.name).font(Theme.Typography.rowTitle).foregroundColor(.primary)
                            Text(tripBalanceLine(group))
                                .font(Theme.Typography.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding(Theme.Spacing.lg)
                }
                .buttonStyle(.plain)
            }
        }
        .cardSurface()
    }

    private func tripBalanceLine(_ group: SplitGroup) -> String {
        let nets = SplitBalances.tripNets(group: group, snapshot: viewModel.splitSnapshot)
        let mine = nets[nil] ?? 0
        if mine > 0 { return "\(SplitStrings.tripBalanceYouOwed) \(viewModel.formattedMinor(mine))" }
        if mine < 0 { return "\(SplitStrings.tripBalanceYouOwe) \(viewModel.formattedMinor(mine))" }
        return SplitStrings.tripSettled
    }
}

struct TripEditorSheet: View {
    @EnvironmentObject var viewModel: ExpenseViewModel
    @Environment(\.dismiss) private var dismiss
    var existing: SplitGroup?
    @State private var name = ""
    @State private var emoji = "🧳"
    @State private var members: Set<UUID> = []

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: existing == nil ? SplitStrings.tripNew : SplitStrings.editTrip, onClose: { dismiss() }) {
                Button(SplitStrings.save) { save() }
                    .font(Theme.Typography.rowTitle)
                    .foregroundColor(.appPrimary)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    TextField(SplitStrings.tripName, text: $name)
                        .font(Theme.Typography.rowTitle)
                        .padding(Theme.Spacing.md)
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous).fill(Color.chipFill))
                    TextField(SplitStrings.tripEmoji, text: $emoji)
                        .font(Theme.Typography.rowTitle)
                        .padding(Theme.Spacing.md)
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous).fill(Color.chipFill))
                    Text(SplitStrings.tripMembers).font(Theme.Typography.sectionTitle)
                    ForEach(viewModel.people.filter { !$0.isArchived }) { person in
                        PillChip(title: person.name, isSelected: members.contains(person.id)) {
                            if members.contains(person.id) { members.remove(person.id) } else { members.insert(person.id) }
                        }
                    }
                }
                .padding(Theme.Spacing.xxl)
            }
        }
        .background(Color.systemBackground)
        .presentationDragIndicator(.visible)
        .onAppear {
            if let existing {
                name = existing.name
                emoji = existing.emoji ?? "🧳"
                members = Set(existing.memberIDs)
            }
        }
    }

    private func save() {
        if existing == nil && !SplitAccess.canCreateTrip(isPro: ProManager.shared.isPro) {
            dismiss()
            return
        }
        var group = existing ?? SplitGroup(name: name)
        group.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        group.emoji = emoji
        group.memberIDs = Array(members)
        viewModel.saveGroup(group)
        dismiss()
    }
}

struct TripDetailView: View {
    @EnvironmentObject var viewModel: ExpenseViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let groupID: UUID
    @State private var chip = 0
    @State private var showingShare = false
    @State private var showingSettle = false

    private var group: SplitGroup? { viewModel.splitGroups.first { $0.id == groupID } }

    var body: some View {
        VStack(spacing: 0) {
            // At accessibility sizes "Share summary" grows wider than the
            // gap beside the trip name and draws over it. The action moves
            // under the header so the name stays readable.
            if dynamicTypeSize.isAccessibilitySize {
                SheetHeader(title: group?.name ?? SplitStrings.tripsSegment, onClose: { dismiss() })
            } else {
                SheetHeader(title: group?.name ?? SplitStrings.tripsSegment, onClose: { dismiss() }) {
                    Button(SplitStrings.tripShare) { showingShare = true }
                        .font(Theme.Typography.rowTitle)
                        .foregroundColor(.appPrimary)
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    // Kept in the scroll view so a wrapped "Share summary"
                    // cannot sit on top of the trip content underneath it.
                    if dynamicTypeSize.isAccessibilitySize {
                        Button { showingShare = true } label: {
                            Text(SplitStrings.tripShare)
                                .font(Theme.Typography.rowTitle)
                                .foregroundColor(.appPrimary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                    if let group {
                        Text(tripLine(group))
                            .font(Theme.Typography.numeric)
                        ChipWrap {
                            PillChip(title: SplitStrings.tripSettle, isSelected: chip == 0) { chip = 0 }
                            PillChip(title: SplitStrings.tripBalances, isSelected: chip == 1) { chip = 1 }
                            PillChip(title: SplitStrings.tripSimplify, isSelected: chip == 2) { chip = 2 }
                        }
                        if chip == 1 { balances(group) }
                        else if chip == 2 { simplify(group) }
                        else { settleBlock(group) }
                        expenses(group)
                        Button(group.isArchived ? SplitStrings.unarchiveTrip : SplitStrings.tripArchive) {
                            var copy = group
                            copy.isArchived.toggle()
                            viewModel.saveGroup(copy)
                        }
                        .font(Theme.Typography.rowTitle)
                        .foregroundColor(.appPrimary)
                    }
                }
                .padding(Theme.Spacing.xxl)
            }
        }
        .background(Color.systemBackground)
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showingShare) {
            ShareSheet(items: [summaryText])
        }
        .sheet(isPresented: $showingSettle) {
            TripPaymentSheet(groupID: groupID)
        }
    }

    private func tripLine(_ group: SplitGroup) -> String {
        let mine = SplitBalances.tripNets(group: group, snapshot: viewModel.splitSnapshot)[nil] ?? 0
        if mine > 0 { return "\(SplitStrings.tripBalanceYouOwed) \(viewModel.formattedMinor(mine))" }
        if mine < 0 { return "\(SplitStrings.tripBalanceYouOwe) \(viewModel.formattedMinor(mine))" }
        return SplitStrings.tripSettled
    }

    private func balances(_ group: SplitGroup) -> some View {
        let nets = SplitBalances.tripNets(group: group, snapshot: viewModel.splitSnapshot)
        return VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            balanceRow(SplitStrings.you, nets[nil] ?? 0)
            ForEach(group.memberIDs, id: \.self) { id in
                balanceRow(viewModel.personName(id), nets[id] ?? 0)
            }
        }
        .padding(Theme.Spacing.lg)
        .cardSurface()
    }

    private func balanceRow(_ name: String, _ net: Int64) -> some View {
        HStack {
            Text(name).font(Theme.Typography.rowTitle)
            Spacer()
            Text(net == 0 ? SplitStrings.settled : viewModel.formattedMinor(net))
                .font(Theme.Typography.numericSmall)
                .foregroundColor(net > 0 ? Theme.Colors.owed : net < 0 ? Theme.Colors.owe : .secondary)
        }
    }

    private func simplify(_ group: SplitGroup) -> some View {
        let nets = SplitBalances.tripNets(group: group, snapshot: viewModel.splitSnapshot)
        var names: [UUID?: String] = [nil: SplitStrings.you]
        for id in group.memberIDs { names[id] = viewModel.personName(id) }
        let transfers = group.simplifyDebts ? SplitSimplify.transfers(nets: nets, names: names) : []
        return VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(SplitStrings.tripSimplifyNote)
                .font(Theme.Typography.caption)
                .foregroundColor(.secondary)
            if transfers.isEmpty {
                Text(SplitStrings.noSuggestions).font(Theme.Typography.rowTitle)
            } else {
                ForEach(Array(transfers.enumerated()), id: \.offset) { _, transfer in
                    Text(SplitStrings.tripPays(
                        from: viewModel.personName(transfer.from),
                        to: viewModel.personName(transfer.to),
                        amount: viewModel.formattedMinor(transfer.amountMinor)
                    ))
                    .font(Theme.Typography.rowTitle)
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .cardSurface()
    }

    private func settleBlock(_ group: SplitGroup) -> some View {
        PrimaryGradientButton(title: SplitStrings.recordPayment, width: .expanded) {
            showingSettle = true
        }
    }

    private func expenses(_ group: SplitGroup) -> some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            ForEach(viewModel.expenses.filter { $0.splitGroupID == group.id }) { expense in
                // Side by side, a large amount such as ₹2,40,000.00 breaks
                // across lines in the middle of the number.
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                        Text(expense.title).font(Theme.Typography.rowTitle)
                        Text(viewModel.formattedAmount(expense.amount))
                            .font(Theme.Typography.numericSmall)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    HStack {
                        Text(expense.title).font(Theme.Typography.rowTitle)
                        Spacer()
                        Text(viewModel.formattedAmount(expense.amount))
                            .font(Theme.Typography.numericSmall)
                    }
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .cardSurface()
    }

    private var summaryText: String {
        guard let group else { return "" }
        let nets = SplitBalances.tripNets(group: group, snapshot: viewModel.splitSnapshot)
        var lines = ["\(group.emoji ?? "") \(group.name)"]
        lines.append("\(SplitStrings.you): \(viewModel.formattedMinor(nets[nil] ?? 0))")
        for id in group.memberIDs {
            lines.append("\(viewModel.personName(id)): \(viewModel.formattedMinor(nets[id] ?? 0))")
        }
        var names: [UUID?: String] = [nil: SplitStrings.you]
        for id in group.memberIDs { names[id] = viewModel.personName(id) }
        for transfer in SplitSimplify.transfers(nets: nets, names: names) {
            lines.append(SplitStrings.tripPays(from: viewModel.personName(transfer.from), to: viewModel.personName(transfer.to), amount: viewModel.formattedMinor(transfer.amountMinor)))
        }
        return lines.joined(separator: "\n")
    }
}

struct TripPaymentSheet: View {
    @EnvironmentObject var viewModel: ExpenseViewModel
    @Environment(\.dismiss) private var dismiss
    let groupID: UUID
    @State private var fromID: UUID?
    @State private var toID: UUID?
    @State private var amountText = ""

    private var group: SplitGroup? { viewModel.splitGroups.first { $0.id == groupID } }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: SplitStrings.recordPayment, onClose: { dismiss() }) {
                Button(SplitStrings.save) { save() }
                    .font(Theme.Typography.rowTitle)
                    .foregroundColor(.appPrimary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    Text(SplitStrings.whoPaid).font(Theme.Typography.sectionTitle)
                    memberChips(selection: $fromID)
                    Text(SplitStrings.whoReceived).font(Theme.Typography.sectionTitle)
                    memberChips(selection: $toID)
                    TextField(SplitStrings.amount, text: $amountText)
                        .keyboardType(.decimalPad)
                        .font(Theme.Typography.numeric)
                        .padding(Theme.Spacing.md)
                        .background(RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous).fill(Color.chipFill))
                        .accessibilityLabel(SplitStrings.amount)
                }
                .padding(Theme.Spacing.xxl)
            }
        }
        .background(Color.systemBackground)
        .accessibilityAddTraits(.isModal)
    }

    private func memberChips(selection: Binding<UUID?>) -> some View {
        ChipWrap {
            PillChip(title: SplitStrings.you, isSelected: selection.wrappedValue == nil) {
                selection.wrappedValue = nil
            }
            ForEach(group?.memberIDs ?? [], id: \.self) { id in
                PillChip(title: viewModel.personName(id), isSelected: selection.wrappedValue == id) {
                    selection.wrappedValue = id
                }
            }
        }
    }

    private func save() {
        guard let value = Double(amountText.replacingOccurrences(of: ",", with: ".")), value > 0 else { return }
        let settlement = Settlement(
            fromPersonID: fromID,
            toPersonID: toID,
            amountMinor: SplitMath.minorUnits(value, digits: viewModel.splitDigits),
            groupID: groupID
        )
        viewModel.recordSettlement(settlement)
        dismiss()
    }
}
