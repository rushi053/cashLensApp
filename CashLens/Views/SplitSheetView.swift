import SwiftUI

struct SplitSheetView: View {
    @ObservedObject var viewModel: ExpenseViewModel
    let total: Double
    var allowsTrip: Bool = false
    @Binding var draft: SplitDraft
    var onDone: () -> Void
    var onRemove: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @EnvironmentObject private var proManager: ProManager
    @State private var showingAddPerson = false
    @State private var showingTripPaywall = false
    @State private var friendPaid = false

    private var digits: Int { viewModel.splitDigits }
    private var totalMinor: Int64 { SplitMath.minorUnits(total, digits: digits) }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(
                eyebrow: SplitStrings.pill,
                title: SplitStrings.title,
                escapeClosesSheet: !showingAddPerson,
                onClose: { dismiss() }
            ) {
                Button(SplitStrings.done) {
                    onDone()
                    dismiss()
                }
                .font(Theme.Typography.rowTitle)
                .foregroundColor(canSave ? .appPrimary : .secondary)
                .disabled(!canSave)
                .accessibilityHint(canSave ? "" : SplitStrings.fixRemainder)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                    paidBySection
                    peopleSection
                    modeSection
                    participantSection
                    remainderSection
                    previewSection
                    if allowsTrip {
                        tripSection
                    }
                    Button(SplitStrings.remove, role: .destructive) {
                        onRemove()
                        dismiss()
                    }
                    .font(Theme.Typography.rowTitle)
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, Theme.Spacing.xxl)
                .padding(.top, Theme.Spacing.xl)
                .padding(.bottom, Theme.Spacing.xxxl)
            }
        }
        .background(Color.systemBackground)
        .accessibilityAddTraits(.isModal)
        .presentationDragIndicator(.visible)
        .presentationDetents([.large])
        .sheet(isPresented: $showingAddPerson) {
            AddPersonSheet(viewModel: viewModel) { person in
                add(person)
            }
        }
        .sheet(isPresented: $showingTripPaywall) {
            PaywallView(context: .trips)
        }
        .onAppear {
            friendPaid = draft.payerPersonID != nil
            if draft.rows.isEmpty {
                draft.rows = [SplitDraftRow(personID: nil, name: SplitStrings.you, included: true, sortIndex: 0, inputText: "", shares: 1)]
            }
            prefillIfNeeded()
        }
    }

    private var paidBySection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(SplitStrings.paidBy)
                .font(Theme.Typography.sectionTitle)
            HStack(spacing: Theme.Spacing.sm) {
                PillChip(title: SplitStrings.paidByYou, isSelected: !friendPaid) {
                    friendPaid = false
                    draft.payerPersonID = nil
                }
                PillChip(title: SplitStrings.paidByFriend, isSelected: friendPaid) {
                    friendPaid = true
                    draft.payerPersonID = draft.rows.compactMap(\.personID).first
                }
            }
            if friendPaid {
                let friends = draft.rows.compactMap(\.personID)
                if friends.isEmpty {
                    Text(SplitStrings.pickFriend)
                        .font(Theme.Typography.caption)
                        .foregroundColor(.secondary)
                } else {
                    ChipWrap {
                        ForEach(friends, id: \.self) { id in
                            PillChip(title: viewModel.personName(id), isSelected: draft.payerPersonID == id) {
                                draft.payerPersonID = id
                            }
                        }
                    }
                }
            }
        }
    }

    private var peopleSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(SplitStrings.people)
                .font(Theme.Typography.sectionTitle)
            ChipWrap {
                ForEach(recentPeople) { person in
                    PillChip(title: person.name, isSelected: false) {
                        add(person)
                    }
                }
                PillChip(title: SplitStrings.addPerson, icon: "plus", isSelected: false) {
                    showingAddPerson = true
                }
            }
        }
    }

    private var modeSection: some View {
        ChipWrap {
            PillChip(title: SplitStrings.modeEqual, isSelected: draft.mode == .equal, shape: .rounded) {
                draft.mode = .equal
                prefillIfNeeded(force: true)
            }
            PillChip(title: SplitStrings.modeAmount, isSelected: draft.mode == .amount, shape: .rounded) {
                draft.mode = .amount
                prefillIfNeeded(force: true)
            }
            PillChip(title: SplitStrings.modePercent, isSelected: draft.mode == .percent, shape: .rounded) {
                draft.mode = .percent
                prefillIfNeeded(force: true)
            }
            PillChip(title: SplitStrings.modeShares, isSelected: draft.mode == .shares, shape: .rounded) {
                draft.mode = .shares
            }
        }
    }

    private var participantSection: some View {
        VStack(spacing: 0) {
            ForEach($draft.rows) { $row in
                participantRow($row)
                if row.id != draft.rows.last?.id {
                    Divider().padding(.leading, Theme.Spacing.lg)
                }
            }
        }
        .cardSurface()
    }

    @ViewBuilder
    private func participantRow(_ row: Binding<SplitDraftRow>) -> some View {
        let allocation = allocations?.first { $0.personID == row.wrappedValue.personID && $0.sortIndex == row.wrappedValue.sortIndex }
        let amountText = allocation.map { viewModel.formattedMinor($0.amountMinor) } ?? "—"
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            HStack(spacing: Theme.Spacing.sm) {
                Button {
                    row.wrappedValue.included.toggle()
                    HapticManager.shared.lightTap()
                } label: {
                    Image(systemName: row.wrappedValue.included ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: Theme.Icon.row, weight: .semibold))
                        .foregroundColor(row.wrappedValue.included ? .appPrimary : .secondary)
                }
                .accessibilityLabel(row.wrappedValue.included ? SplitStrings.includeInSplit : SplitStrings.excludedFromSplit)
                PersonAvatar(name: row.wrappedValue.name, size: 32)
                Text(row.wrappedValue.name)
                    .font(Theme.Typography.rowTitle)
                    .foregroundColor(.primary)
                Spacer()
                if row.wrappedValue.personID != nil {
                    Button {
                        draft.rows.removeAll { $0.id == row.wrappedValue.id }
                        if draft.payerPersonID == row.wrappedValue.personID {
                            draft.payerPersonID = draft.rows.compactMap(\.personID).first
                        }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.secondary)
                    }
                    .accessibilityLabel("Remove \(row.wrappedValue.name)")
                }
            }
            if row.wrappedValue.included {
                switch draft.mode {
                case .equal:
                    Text(amountText)
                        .font(Theme.Typography.numericSmall)
                        .foregroundColor(.secondary)
                case .amount, .percent:
                    let field = TextField(draft.mode == .percent ? "0" : "0.00", text: row.inputText)
                        .keyboardType(.decimalPad)
                        .font(Theme.Typography.rowTitle)
                        .padding(.horizontal, Theme.Spacing.md)
                        .padding(.vertical, Theme.Spacing.sm)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                                .fill(Color.chipFill)
                        )
                    let computed = Text(amountText)
                        .font(Theme.Typography.numericSmall)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                            field
                            computed
                        }
                    } else {
                        HStack(spacing: Theme.Spacing.sm) {
                            field
                            computed
                        }
                    }
                case .shares:
                    let stepper = Stepper(value: row.shares, in: 0...99) {
                        Text("\(row.wrappedValue.shares)×")
                            .font(Theme.Typography.numericSmall)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .onChange(of: row.wrappedValue.shares) { _, _ in
                        HapticManager.shared.lightTap()
                    }
                    let computed = Text(amountText)
                        .font(Theme.Typography.numericSmall)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                            stepper
                            computed
                        }
                    } else {
                        HStack {
                            stepper
                            Spacer()
                            computed
                        }
                    }
                }
            }
        }
        .padding(Theme.Spacing.lg)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(row.wrappedValue.name), \(row.wrappedValue.included ? SplitStrings.includeInSplit : SplitStrings.excludedFromSplit), \(amountText)")
    }

    private var remainderSection: some View {
        Text(remainderText)
            .font(Theme.Typography.rowTitle)
            .foregroundColor(canSave ? Theme.Colors.owed : Theme.Colors.owe)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityValue(remainderText)
    }

    private var previewSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            if let allocations {
                let your = allocations.first { $0.personID == nil }?.amountMinor ?? 0
                Text("\(SplitStrings.previewYou) \(viewModel.formattedMinor(your))")
                    .font(Theme.Typography.subsectionTitle)
                ForEach(allocations.filter { $0.personID != nil }, id: \.sortIndex) { row in
                    let name = viewModel.personName(row.personID)
                    if draft.payerPersonID == nil {
                        Text(SplitStrings.owesYou(name: name, amount: viewModel.formattedMinor(row.amountMinor)))
                            .font(Theme.Typography.caption)
                            .foregroundColor(Theme.Colors.owed)
                    } else if row.personID == nil {
                        Text(SplitStrings.youOwe(name: viewModel.personName(draft.payerPersonID), amount: viewModel.formattedMinor(row.amountMinor)))
                            .font(Theme.Typography.caption)
                            .foregroundColor(Theme.Colors.owe)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.lg)
        .cardSurface()
    }

    private var tripSection: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
            Text(SplitStrings.addToTrip)
                .font(Theme.Typography.sectionTitle)
            if SplitAccess.tripsUnlocked(isPro: proManager.isPro) {
                ChipWrap {
                    PillChip(title: SplitStrings.noTrip, isSelected: draft.groupID == nil) {
                        draft.groupID = nil
                    }
                    ForEach(viewModel.splitGroups.filter { !$0.isArchived }) { group in
                        PillChip(title: "\(group.emoji ?? "") \(group.name)", isSelected: draft.groupID == group.id) {
                            draft.groupID = group.id
                        }
                    }
                }
            } else {
                if let groupID = draft.groupID,
                   let group = viewModel.splitGroups.first(where: { $0.id == groupID }) {
                    Text("\(group.emoji ?? "") \(group.name)")
                        .font(Theme.Typography.rowTitle)
                        .foregroundColor(.primary)
                }
                Button {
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
                }
                .buttonStyle(.plain)
                .accessibilityLabel(SplitStrings.tripsLocked)
                .accessibilityHint("Upgrade to Pro")
            }
        }
    }

    private var recentPeople: [Person] {
        let selected = Set(draft.rows.compactMap(\.personID))
        return viewModel.people
            .filter { !$0.isArchived && $0.mergedIntoID == nil && !selected.contains($0.id) }
            .sorted { ($0.lastUsedAt ?? $0.createdAt) > ($1.lastUsedAt ?? $1.createdAt) }
            .prefix(8)
            .map { $0 }
    }

    private var allocations: [SplitMath.Allocation]? {
        let participants = draft.includedRows.map {
            SplitMath.Participant(
                personID: $0.personID,
                sortIndex: $0.sortIndex,
                inputValue: parse($0.inputText),
                shares: $0.shares
            )
        }
        return SplitMath.allocate(mode: draft.mode, totalMinor: totalMinor, participants: participants, digits: digits)
    }

    private var canSave: Bool {
        guard totalMinor > 0 else { return false }
        guard draft.includedRows.contains(where: { $0.personID != nil }) else { return false }
        if friendPaid && draft.payerPersonID == nil { return false }
        return allocations != nil
    }

    private var remainderText: String {
        switch draft.mode {
        case .equal:
            let included = draft.includedRows
            guard !included.isEmpty else { return SplitStrings.nobodyIncluded }
            let each = totalMinor / Int64(included.count)
            var text = SplitStrings.equalEach(
                total: viewModel.formattedMinor(totalMinor),
                count: included.count,
                each: viewModel.formattedMinor(each)
            )
            if let receiver = SplitMath.equalRemainderReceiver(
                totalMinor: totalMinor,
                participants: included.map { SplitMath.Participant(personID: $0.personID, sortIndex: $0.sortIndex) }
            ) {
                let name = receiver.personID == nil ? SplitStrings.you : viewModel.personName(receiver.personID)
                let unit = SplitMath.amount(fromMinor: 1, digits: digits)
                text += " · " + SplitStrings.remainder(viewModel.formattedAmount(unit), name: name)
            }
            return text
        case .amount:
            let assigned = draft.includedRows.reduce(0.0) { $0 + (parse($1.inputText) ?? 0) }
            let assignedMinor = SplitMath.minorUnits(assigned, digits: digits)
            if assignedMinor == totalMinor { return SplitStrings.doneAll }
            if assignedMinor < totalMinor { return SplitStrings.leftAmount(viewModel.formattedMinor(totalMinor - assignedMinor)) }
            return SplitStrings.overAmount(viewModel.formattedMinor(assignedMinor - totalMinor))
        case .percent:
            let sum = draft.includedRows.reduce(0.0) { $0 + (parse($1.inputText) ?? 0) }
            let bp = Int((sum * 100).rounded())
            if bp == 10_000 { return SplitStrings.percentDone }
            if bp < 10_000 { return SplitStrings.leftPercent(String(format: "%.2f", Double(10_000 - bp) / 100)) }
            return SplitStrings.overPercent(String(format: "%.2f", Double(bp - 10_000) / 100))
        case .shares:
            let count = draft.includedRows.reduce(0) { $0 + max(0, $1.shares) }
            guard count > 0 else { return SplitStrings.nobodyIncluded }
            let each = totalMinor / Int64(count)
            return SplitStrings.sharesLine(count: count, each: viewModel.formattedMinor(each))
        }
    }

    private func add(_ person: Person) {
        guard !draft.rows.contains(where: { $0.personID == person.id }) else { return }
        let nextIndex = (draft.rows.map(\.sortIndex).max() ?? 0) + 1
        draft.rows.append(SplitDraftRow(personID: person.id, name: person.name, included: true, sortIndex: nextIndex, inputText: "", shares: 1))
        if friendPaid && draft.payerPersonID == nil { draft.payerPersonID = person.id }
        prefillIfNeeded(force: true)
        HapticManager.shared.lightTap()
    }

    private func prefillIfNeeded(force: Bool = false) {
        let included = draft.rows.filter(\.included)
        guard !included.isEmpty, totalMinor > 0 else { return }
        if draft.mode == .amount && (force || included.allSatisfy({ $0.inputText.isEmpty })) {
            let rows = SplitMath.equal(
                totalMinor: totalMinor,
                participants: included.map { SplitMath.Participant(personID: $0.personID, sortIndex: $0.sortIndex) }
            )
            for index in draft.rows.indices where draft.rows[index].included {
                if let match = rows.first(where: { $0.personID == draft.rows[index].personID && $0.sortIndex == draft.rows[index].sortIndex }) {
                    draft.rows[index].inputText = String(format: "%.\(digits)f", SplitMath.amount(fromMinor: match.amountMinor, digits: digits))
                }
            }
        }
        if draft.mode == .percent && (force || included.allSatisfy({ $0.inputText.isEmpty })) {
            let base = (10000 / included.count)
            var leftover = 10000 - base * included.count
            for index in draft.rows.indices where draft.rows[index].included {
                let extra = leftover > 0 ? 1 : 0
                leftover -= extra
                draft.rows[index].inputText = String(format: "%.2f", Double(base + extra) / 100)
            }
        }
    }

    private func parse(_ text: String) -> Double? {
        Double(text.replacingOccurrences(of: ",", with: "."))
    }
}

struct AddPersonSheet: View {
    @ObservedObject var viewModel: ExpenseViewModel
    var onAdd: (Person) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var showingContacts = false
    @State private var duplicateName: String?

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: SplitStrings.addPerson, onClose: { dismiss() }) {
                Button(SplitStrings.addPerson) { attemptAdd(force: false) }
                    .font(Theme.Typography.rowTitle)
                    .foregroundColor(.appPrimary)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
                    TextField(SplitStrings.namePlaceholder, text: $name)
                        .font(Theme.Typography.rowTitle)
                        .textInputAutocapitalization(.words)
                        .padding(Theme.Spacing.md)
                        .background(
                            RoundedRectangle(cornerRadius: Theme.Radius.row, style: .continuous)
                                .fill(Color.chipFill)
                        )
                    PillChip(title: SplitStrings.fromContacts, icon: "person.crop.circle", isSelected: false) {
                        showingContacts = true
                    }
                    let matches = viewModel.people.filter {
                        !$0.isArchived && $0.name.localizedCaseInsensitiveContains(name) && !name.isEmpty
                    }
                    ForEach(matches) { person in
                        Button {
                            onAdd(person)
                            dismiss()
                        } label: {
                            HStack(spacing: Theme.Spacing.sm) {
                                PersonAvatar(name: person.name, colorIndex: person.colorIndex, size: 32)
                                Text(person.name)
                                    .font(Theme.Typography.rowTitle)
                                    .foregroundColor(.primary)
                                Spacer()
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(Theme.Spacing.xxl)
            }
        }
        .background(Color.systemBackground)
        .presentationDragIndicator(.visible)
        .presentationDetents([.medium, .large])
        .sheet(isPresented: $showingContacts) {
            ContactNamePicker { picked in
                name = picked
                // The picker dismisses itself after a selection. Setting
                // showingContacts false here dismisses a second time and
                // closes this Add person sheet before the name can be saved.
            }
        }
        .alert(SplitStrings.duplicate(duplicateName ?? ""), isPresented: Binding(
            get: { duplicateName != nil },
            set: { if !$0 { duplicateName = nil } }
        )) {
            Button(SplitStrings.duplicateAdd) { attemptAdd(force: true) }
            Button(SplitStrings.cancel, role: .cancel) { duplicateName = nil }
        }
    }

    private func attemptAdd(force: Bool) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if !force, viewModel.people.contains(where: { $0.name.compare(trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame && !$0.isArchived }) {
            duplicateName = trimmed
            return
        }
        if let person = viewModel.addPerson(named: trimmed) {
            onAdd(person)
            dismiss()
        }
    }
}
