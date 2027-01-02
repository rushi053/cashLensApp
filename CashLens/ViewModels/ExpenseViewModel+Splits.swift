import CoreData
import Foundation

extension ExpenseViewModel {
    /// Pro checks run on the main actor. Off the main thread this stays
    /// locked, so a background caller cannot create a trip.
    private static var proUnlockedForTrips: Bool {
        guard Thread.isMainThread else { return false }
        return MainActor.assumeIsolated { ProManager.shared.isPro }
    }

    var splitDigits: Int { selectedCurrency.fractionDigits }

    var splitSnapshot: SplitBalances.Snapshot {
        SplitBalances.Snapshot(expenses: expenses, shares: splitShares, settlements: settlements, people: people)
    }

    func loadSplits() {
        viewContext.performAndWait {
            people = fetchPeople()
            splitShares = fetchShares()
            settlements = fetchSettlements()
            splitGroups = fetchGroups()
        }
    }

    func personName(_ id: UUID?) -> String {
        guard let id else { return SplitStrings.you }
        if let person = people.first(where: { $0.id == id }) {
            return person.name
        }
        return SplitStrings.deletedPerson
    }

    func shares(for expenseID: UUID) -> [SplitShare] {
        splitShares.filter { $0.expenseID == expenseID }.sorted { $0.sortIndex < $1.sortIndex }
    }

    func balanceMinor(for personID: UUID) -> Int64 {
        SplitBalances.balance(for: personID, in: splitSnapshot, digits: splitDigits)
    }

    func formattedMinor(_ minor: Int64) -> String {
        formattedAmount(SplitMath.amount(fromMinor: abs(minor), digits: splitDigits))
    }

    @discardableResult
    func addPerson(named raw: String) -> Person? {
        let name = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !name.isEmpty else { return nil }
        let person = Person(name: name, colorIndex: people.count % 8, lastUsedAt: Date())
        let entity = PersonEntity(context: viewContext)
        entity.apply(person)
        guard saveContext() else { return nil }
        people.append(person)
        return person
    }

    func renamePerson(_ id: UUID, to raw: String) {
        let name = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60))
        guard !name.isEmpty, let index = people.firstIndex(where: { $0.id == id }) else { return }
        people[index].name = name
        updatePersonEntity(people[index])
    }

    func setPersonArchived(_ id: UUID, archived: Bool) {
        guard let index = people.firstIndex(where: { $0.id == id }) else { return }
        people[index].isArchived = archived
        updatePersonEntity(people[index])
    }

    func markPersonUsed(_ id: UUID) {
        guard let index = people.firstIndex(where: { $0.id == id }) else { return }
        people[index].lastUsedAt = Date()
        updatePersonEntity(people[index])
    }

    func markReminded(_ id: UUID) {
        guard let index = people.firstIndex(where: { $0.id == id }) else { return }
        people[index].lastRemindedAt = Date()
        updatePersonEntity(people[index])
    }

    /// Merge source into target. Source stays as an archived tombstone.
    func mergePerson(_ sourceID: UUID, into targetID: UUID) {
        guard sourceID != targetID else { return }
        for index in splitShares.indices where splitShares[index].personID == sourceID {
            splitShares[index].personID = targetID
            updateShareEntity(splitShares[index])
        }
        for index in settlements.indices {
            if settlements[index].fromPersonID == sourceID { settlements[index].fromPersonID = targetID }
            if settlements[index].toPersonID == sourceID { settlements[index].toPersonID = targetID }
            updateSettlementEntity(settlements[index])
        }
        for index in expenses.indices where expenses[index].splitPayerPersonID == sourceID {
            expenses[index].splitPayerPersonID = targetID
            writeSplitFields(expenses[index])
        }
        for index in splitGroups.indices {
            splitGroups[index].memberIDs = splitGroups[index].memberIDs.map { $0 == sourceID ? targetID : $0 }
            updateGroupEntity(splitGroups[index])
        }
        if let index = people.firstIndex(where: { $0.id == sourceID }) {
            people[index].mergedIntoID = targetID
            people[index].isArchived = true
            updatePersonEntity(people[index])
        }
        _ = saveContext()
    }

    /// Delete anyway: missing shares are added to your share.
    func deletePersonAnyway(_ personID: UUID) {
        let affected = Set(splitShares.filter { $0.personID == personID }.map(\.expenseID))
        for expenseID in affected {
            var rows = shares(for: expenseID)
            let removed = rows.filter { $0.personID == personID }.reduce(Int64(0)) { $0 + $1.amountMinor }
            rows.removeAll { $0.personID == personID }
            if let yours = rows.firstIndex(where: { $0.personID == nil }) {
                rows[yours].amountMinor += removed
            } else if removed > 0 {
                rows.append(SplitShare(expenseID: expenseID, personID: nil, amountMinor: removed, sortIndex: 0))
            }
            replaceShares(rows, for: expenseID)
            if let index = expenses.firstIndex(where: { $0.id == expenseID }) {
                expenses[index].splitYourShareMinor = rows.first(where: { $0.personID == nil })?.amountMinor ?? 0
                if expenses[index].splitPayerPersonID == personID {
                    expenses[index].splitPayerPersonID = nil
                }
                writeSplitFields(expenses[index])
            }
        }
        settlements.removeAll { settlement in
            let hit = settlement.fromPersonID == personID || settlement.toPersonID == personID
            if hit { deleteSettlementEntity(settlement.id) }
            return hit
        }
        if let index = people.firstIndex(where: { $0.id == personID }) {
            people[index].isArchived = true
            people[index].name = people[index].name
            updatePersonEntity(people[index])
        }
        _ = saveContext()
        loadSplits()
        reloadSplitExpenses()
    }

    func applySplit(draft: SplitDraft, to expense: inout Expense) -> Bool {
        let total = SplitMath.minorUnits(expense.amount, digits: splitDigits)
        guard total > 0 else { return false }
        let participants = draft.includedRows.map { row in
            SplitMath.Participant(
                personID: row.personID,
                sortIndex: row.sortIndex,
                inputValue: Double(row.inputText.replacingOccurrences(of: ",", with: ".")),
                shares: row.shares
            )
        }
        guard participants.contains(where: { $0.personID != nil }) || draft.payerPersonID != nil else { return false }
        guard !participants.isEmpty else { return false }
        guard let allocations = SplitMath.allocate(mode: draft.mode, totalMinor: total, participants: participants, digits: splitDigits) else {
            return false
        }
        let yourShare = allocations.first(where: { $0.personID == nil })?.amountMinor ?? 0
        expense.splitMode = draft.mode
        expense.splitPayerPersonID = draft.payerPersonID
        expense.splitYourShareMinor = yourShare
        let proposedGroup = draft.groupID
        if SplitAccess.canAssignExpense(to: proposedGroup, existingGroupID: expense.splitGroupID, isPro: Self.proUnlockedForTrips) {
            expense.splitGroupID = proposedGroup
        }
        let rows = allocations.map { allocation in
            SplitShare(
                expenseID: expense.id,
                personID: allocation.personID,
                amountMinor: allocation.amountMinor,
                inputValue: allocation.inputValue,
                sortIndex: allocation.sortIndex
            )
        }
        replaceShares(rows, for: expense.id)
        for row in draft.includedRows {
            if let id = row.personID { markPersonUsed(id) }
        }
        if let payer = draft.payerPersonID { markPersonUsed(payer) }
        writeSplitFields(expense)
        if let index = expenses.firstIndex(where: { $0.id == expense.id }) {
            expenses[index] = expense
        }
        rederiveLinkedRefunds(of: expense.id)
        return saveContext()
    }

    func removeSplit(from expenseID: UUID) {
        replaceShares([], for: expenseID)
        if let index = expenses.firstIndex(where: { $0.id == expenseID }) {
            expenses[index].splitMode = nil
            expenses[index].splitPayerPersonID = nil
            expenses[index].splitYourShareMinor = nil
            expenses[index].splitGroupID = nil
            writeSplitFields(expenses[index])
        }
        // Linked refunds keep their own shares only while the original stays split.
        for refund in expenses where refund.refundOfExpenseID == expenseID {
            removeSplit(from: refund.id)
        }
        _ = saveContext()
    }

    func deleteShares(for expenseIDs: Set<UUID>) {
        guard !expenseIDs.isEmpty else { return }
        let request = NSFetchRequest<SplitShareEntity>(entityName: "SplitShareEntity")
        request.predicate = NSPredicate(format: "expenseID IN %@", Array(expenseIDs) as CVarArg)
        if let rows = try? viewContext.fetch(request) {
            rows.forEach { viewContext.delete($0) }
        }
        splitShares.removeAll { expenseIDs.contains($0.expenseID) }
    }

    /// Recompute stored shares after the currency's minor unit changes.
    func recomputeSplitsForCurrentCurrency() {
        let digits = splitDigits
        let grouped = Dictionary(grouping: splitShares, by: \.expenseID)
        for (expenseID, rows) in grouped {
            guard let index = expenses.firstIndex(where: { $0.id == expenseID }),
                  let mode = expenses[index].splitMode else { continue }
            let total = SplitMath.minorUnits(expenses[index].amount, digits: digits)
            let participants = rows.map { row in
                SplitMath.Participant(
                    personID: row.personID,
                    sortIndex: row.sortIndex,
                    inputValue: row.inputValue,
                    shares: Int(row.inputValue ?? 1)
                )
            }
            guard let allocations = SplitMath.allocate(mode: mode, totalMinor: total, participants: participants, digits: digits) else { continue }
            let next = allocations.map {
                SplitShare(expenseID: expenseID, personID: $0.personID, amountMinor: $0.amountMinor, inputValue: $0.inputValue, sortIndex: $0.sortIndex)
            }
            replaceShares(next, for: expenseID)
            expenses[index].splitYourShareMinor = next.first(where: { $0.personID == nil })?.amountMinor ?? 0
            writeSplitFields(expenses[index])
        }
        _ = saveContext()
    }

    /// When a split expense's amount changes, recompute equal/shares/percent.
    /// Exact amounts stay put only when they still add up.
    @discardableResult
    func recomputeSplitAfterAmountChange(_ expense: Expense) -> Bool {
        guard let mode = expense.splitMode else { return true }
        let rows = shares(for: expense.id)
        let total = SplitMath.minorUnits(expense.amount, digits: splitDigits)
        let participants = rows.map {
            SplitMath.Participant(personID: $0.personID, sortIndex: $0.sortIndex, inputValue: $0.inputValue, shares: Int($0.inputValue ?? 1))
        }
        guard let allocations = SplitMath.allocate(mode: mode, totalMinor: total, participants: participants, digits: splitDigits) else {
            return false
        }
        let next = allocations.map {
            SplitShare(expenseID: expense.id, personID: $0.personID, amountMinor: $0.amountMinor, inputValue: $0.inputValue, sortIndex: $0.sortIndex)
        }
        replaceShares(next, for: expense.id)
        if let index = expenses.firstIndex(where: { $0.id == expense.id }) {
            expenses[index].splitYourShareMinor = next.first(where: { $0.personID == nil })?.amountMinor ?? 0
            writeSplitFields(expenses[index])
        }
        rederiveLinkedRefunds(of: expense.id)
        return true
    }

    func rederiveLinkedRefunds(of originalID: UUID) {
        guard let original = expenses.first(where: { $0.id == originalID }), original.splitMode != nil else { return }
        let originalShares = shares(for: originalID)
        let weights = originalShares.map { max(0, Int($0.amountMinor)) }
        guard weights.reduce(0, +) > 0 else { return }
        for refund in expenses where refund.isRefund && refund.refundOfExpenseID == originalID {
            let total = SplitMath.minorUnits(refund.amount, digits: splitDigits)
            let participants = originalShares.map {
                SplitMath.Participant(personID: $0.personID, sortIndex: $0.sortIndex, inputValue: Double($0.amountMinor))
            }
            let allocations = SplitMath.weighted(totalMinor: total, participants: participants, weights: weights)
            let next = allocations.map {
                SplitShare(expenseID: refund.id, personID: $0.personID, amountMinor: $0.amountMinor, inputValue: $0.inputValue, sortIndex: $0.sortIndex)
            }
            replaceShares(next, for: refund.id)
            if let index = expenses.firstIndex(where: { $0.id == refund.id }) {
                expenses[index].splitMode = original.splitMode
                expenses[index].splitPayerPersonID = original.splitPayerPersonID
                expenses[index].splitYourShareMinor = next.first(where: { $0.personID == nil })?.amountMinor ?? 0
                expenses[index].splitGroupID = original.splitGroupID
                writeSplitFields(expenses[index])
            }
        }
    }

    func recordSettlement(_ settlement: Settlement) {
        guard settlement.isValid else { return }
        let entity = SettlementEntity(context: viewContext)
        entity.apply(settlement)
        guard saveContext() else { return }
        settlements.append(settlement)
    }

    func updateSettlement(_ settlement: Settlement) {
        guard settlement.isValid else { return }
        updateSettlementEntity(settlement)
        if let index = settlements.firstIndex(where: { $0.id == settlement.id }) {
            settlements[index] = settlement
        }
    }

    func deleteSettlement(_ id: UUID) {
        deleteSettlementEntity(id)
        settlements.removeAll { $0.id == id }
        _ = saveContext()
    }

    func saveGroup(_ group: SplitGroup) {
        let exists = splitGroups.contains { $0.id == group.id }
        if !exists && !SplitAccess.canCreateTrip(isPro: Self.proUnlockedForTrips) {
            return
        }
        if let index = splitGroups.firstIndex(where: { $0.id == group.id }) {
            splitGroups[index] = group
            updateGroupEntity(group)
        } else {
            let entity = SplitGroupEntity(context: viewContext)
            entity.apply(group)
            splitGroups.append(group)
        }
        _ = saveContext()
    }

    func clearSplitData() {
        for name in ["PersonEntity", "SplitShareEntity", "SettlementEntity", "SplitGroupEntity"] {
            let request = NSFetchRequest<NSFetchRequestResult>(entityName: name)
            let delete = NSBatchDeleteRequest(fetchRequest: request)
            delete.resultType = .resultTypeObjectIDs
            if let result = try? viewContext.execute(delete) as? NSBatchDeleteResult,
               let ids = result.result as? [NSManagedObjectID] {
                NSManagedObjectContext.mergeChanges(fromRemoteContextSave: [NSDeletedObjectsKey: ids], into: [viewContext])
            }
        }
        people = []
        splitShares = []
        settlements = []
        splitGroups = []
        UserDefaults.standard.removeObject(forKey: UserDefaultsKeys.myUPIID)
    }

    /// Apply a bill template onto a freshly logged expense.
    func applyBillTemplate(_ subscription: Subscription, to expense: inout Expense) {
        guard let mode = subscription.splitMode, let template = subscription.splitTemplate, !template.isEmpty else { return }
        let living = template.filter { entry in
            guard entry.included else { return false }
            guard let personID = entry.personID else { return true }
            return people.contains { $0.id == personID && !$0.isArchived }
        }
        guard living.contains(where: { $0.personID != nil }) else { return }
        var draft = SplitDraft()
        draft.mode = mode
        draft.payerPersonID = subscription.splitPayerPersonID
        draft.groupID = subscription.splitGroupID
        draft.rows = living.enumerated().map { index, entry in
            SplitDraftRow(
                personID: entry.personID,
                name: personName(entry.personID),
                included: true,
                sortIndex: entry.sortIndex == 0 ? index : entry.sortIndex,
                inputText: entry.inputValue.map { String($0) } ?? "",
                shares: max(0, Int(entry.inputValue ?? 1))
            )
        }
        _ = applySplit(draft: draft, to: &expense)
    }

    // MARK: - Private store helpers

    private func fetchPeople() -> [Person] {
        let request = NSFetchRequest<PersonEntity>(entityName: "PersonEntity")
        return ((try? viewContext.fetch(request)) ?? []).map { $0.toPerson() }
    }

    private func fetchShares() -> [SplitShare] {
        let request = NSFetchRequest<SplitShareEntity>(entityName: "SplitShareEntity")
        return ((try? viewContext.fetch(request)) ?? []).map { $0.toShare() }
    }

    private func fetchSettlements() -> [Settlement] {
        let request = NSFetchRequest<SettlementEntity>(entityName: "SettlementEntity")
        return ((try? viewContext.fetch(request)) ?? []).map { $0.toSettlement() }
    }

    private func fetchGroups() -> [SplitGroup] {
        let request = NSFetchRequest<SplitGroupEntity>(entityName: "SplitGroupEntity")
        return ((try? viewContext.fetch(request)) ?? []).map { $0.toGroup() }
    }

    private func updatePersonEntity(_ person: Person) {
        let request = NSFetchRequest<PersonEntity>(entityName: "PersonEntity")
        request.predicate = NSPredicate(format: "id == %@", person.id as CVarArg)
        request.fetchLimit = 1
        if let entity = try? viewContext.fetch(request).first {
            entity.apply(person)
            _ = saveContext()
        }
    }

    private func updateShareEntity(_ share: SplitShare) {
        let request = NSFetchRequest<SplitShareEntity>(entityName: "SplitShareEntity")
        request.predicate = NSPredicate(format: "id == %@", share.id as CVarArg)
        request.fetchLimit = 1
        if let entity = try? viewContext.fetch(request).first {
            entity.apply(share)
        }
    }

    private func updateSettlementEntity(_ settlement: Settlement) {
        let request = NSFetchRequest<SettlementEntity>(entityName: "SettlementEntity")
        request.predicate = NSPredicate(format: "id == %@", settlement.id as CVarArg)
        request.fetchLimit = 1
        if let entity = try? viewContext.fetch(request).first {
            entity.apply(settlement)
            _ = saveContext()
        }
    }

    private func deleteSettlementEntity(_ id: UUID) {
        let request = NSFetchRequest<SettlementEntity>(entityName: "SettlementEntity")
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        if let rows = try? viewContext.fetch(request) {
            rows.forEach { viewContext.delete($0) }
        }
    }

    private func updateGroupEntity(_ group: SplitGroup) {
        let request = NSFetchRequest<SplitGroupEntity>(entityName: "SplitGroupEntity")
        request.predicate = NSPredicate(format: "id == %@", group.id as CVarArg)
        request.fetchLimit = 1
        if let entity = try? viewContext.fetch(request).first {
            entity.apply(group)
        }
    }

    private func replaceShares(_ rows: [SplitShare], for expenseID: UUID) {
        let request = NSFetchRequest<SplitShareEntity>(entityName: "SplitShareEntity")
        request.predicate = NSPredicate(format: "expenseID == %@", expenseID as CVarArg)
        if let existing = try? viewContext.fetch(request) {
            existing.forEach { viewContext.delete($0) }
        }
        splitShares.removeAll { $0.expenseID == expenseID }
        for row in rows {
            let entity = SplitShareEntity(context: viewContext)
            entity.apply(row)
            splitShares.append(row)
        }
    }

    private func writeSplitFields(_ expense: Expense) {
        let request = NSFetchRequest<ExpenseEntity>(entityName: "ExpenseEntity")
        request.predicate = NSPredicate(format: "id == %@", expense.id as CVarArg)
        request.fetchLimit = 1
        guard let entity = try? viewContext.fetch(request).first else { return }
        entity.splitMode = expense.splitMode?.rawValue
        entity.splitPayerPersonID = expense.splitPayerPersonID
        entity.splitYourShareMinor = expense.splitYourShareMinor.map { NSNumber(value: $0) }
        entity.splitGroupID = expense.splitGroupID
    }

    private func reloadSplitExpenses() {
        let request = NSFetchRequest<ExpenseEntity>(entityName: "ExpenseEntity")
        if let rows = try? viewContext.fetch(request) {
            let mapped = Dictionary(uniqueKeysWithValues: rows.map { ($0.id ?? UUID(), $0.toExpense()) })
            for index in expenses.indices {
                if let fresh = mapped[expenses[index].id] {
                    expenses[index] = fresh
                }
            }
        }
    }
}
