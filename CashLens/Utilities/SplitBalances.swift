import Foundation

/// Balances are always derived. Positive means that person owes you.
enum SplitBalances {
    struct Snapshot {
        var expenses: [Expense]
        var shares: [SplitShare]
        var settlements: [Settlement]
        var people: [Person]
    }

    /// Person balance with you, in minor units. Positive = they owe you.
    static func balance(for personID: UUID, in snapshot: Snapshot, digits: Int) -> Int64 {
        var total: Int64 = 0
        let sharesByExpense = Dictionary(grouping: snapshot.shares, by: \.expenseID)

        for expense in snapshot.expenses {
            guard expense.splitMode != nil else { continue }
            let rows = sharesByExpense[expense.id] ?? []
            let sign: Int64 = expense.isRefund ? -1 : 1
            if expense.splitPayerPersonID == nil {
                // You paid. Their share is owed to you.
                if let theirs = rows.first(where: { $0.personID == personID }) {
                    total += sign * theirs.amountMinor
                }
            } else if expense.splitPayerPersonID == personID {
                // They paid. Your share is owed to them, only if you participated.
                if let yours = rows.first(where: { $0.personID == nil }), yours.amountMinor != 0 || rows.contains(where: { $0.personID == nil }) {
                    total -= sign * yours.amountMinor
                }
            }
        }

        for settlement in snapshot.settlements where settlement.isValid {
            // Person → you reduces what they owe.
            if settlement.fromPersonID == personID && settlement.toPersonID == nil {
                total -= settlement.amountMinor
            }
            // You → person increases what they owe (or reduces what you owe).
            if settlement.fromPersonID == nil && settlement.toPersonID == personID {
                total += settlement.amountMinor
            }
        }
        return total
    }

    static func owedToYou(in snapshot: Snapshot, digits: Int) -> Int64 {
        snapshot.people.reduce(Int64(0)) { sum, person in
            let value = balance(for: person.id, in: snapshot, digits: digits)
            return sum + max(0, value)
        }
    }

    static func youOwe(in snapshot: Snapshot, digits: Int) -> Int64 {
        snapshot.people.reduce(Int64(0)) { sum, person in
            let value = balance(for: person.id, in: snapshot, digits: digits)
            return sum + max(0, -value)
        }
    }

    static func hasOpenBalance(in snapshot: Snapshot, digits: Int) -> Bool {
        snapshot.people.contains { balance(for: $0.id, in: snapshot, digits: digits) != 0 }
    }

    /// Amount you still owe `payer` for the friend-paid split pill.
    /// When this bill is already in the snapshot, settlements are included,
    /// so the result can be smaller than `yourShareMinor`. A new unsaved
    /// bill is not in the snapshot yet, so its share is added first.
    static func remainingOwedToPayer(
        payerID: UUID,
        yourShareMinor: Int64,
        expenseAlreadyCounted: Bool,
        snapshot: Snapshot,
        digits: Int
    ) -> Int64 {
        let balance = balance(for: payerID, in: snapshot, digits: digits)
        let projected = expenseAlreadyCounted ? balance : balance - yourShareMinor
        return max(0, -projected)
    }

    /// Net balance of each trip member. Positive = they are owed money.
    /// You are keyed by nil.
    static func tripNets(group: SplitGroup, snapshot: Snapshot) -> [UUID?: Int64] {
        var nets: [UUID?: Int64] = [nil: 0]
        for id in group.memberIDs { nets[id] = 0 }

        let tripExpenses = snapshot.expenses.filter { $0.splitGroupID == group.id && $0.splitMode != nil }
        let sharesByExpense = Dictionary(grouping: snapshot.shares, by: \.expenseID)

        for expense in tripExpenses {
            let sign: Int64 = expense.isRefund ? -1 : 1
            let payer = expense.splitPayerPersonID
            let rows = sharesByExpense[expense.id] ?? []
            let paid = rows.reduce(Int64(0)) { $0 + $1.amountMinor }
            nets[payer, default: 0] += sign * paid
            for row in rows {
                nets[row.personID, default: 0] -= sign * row.amountMinor
            }
        }

        for settlement in snapshot.settlements where settlement.groupID == group.id && settlement.isValid {
            nets[settlement.fromPersonID, default: 0] += settlement.amountMinor
            nets[settlement.toPersonID, default: 0] -= settlement.amountMinor
        }
        return nets
    }
}

enum SplitSimplify {
    struct Transfer: Equatable {
        var from: UUID?
        var to: UUID?
        var amountMinor: Int64
    }

    /// Minimum transfers that zero every balance. Deterministic.
    static func transfers(nets: [UUID?: Int64], names: [UUID?: String]) -> [Transfer] {
        let nonzero = nets.filter { $0.value != 0 }
        guard !nonzero.isEmpty else { return [] }
        if nonzero.count > 12 {
            return greedy(nets: nonzero)
        }
        let ordered = nonzero.keys.sorted { lhs, rhs in
            rank(lhs, names: names) < rank(rhs, names: names)
        }
        var best: [Transfer]?
        search(
            nets: nonzero,
            order: ordered,
            path: [],
            best: &best
        )
        return best ?? greedy(nets: nonzero)
    }

    private static func search(
        nets: [UUID?: Int64],
        order: [UUID?],
        path: [Transfer],
        best: inout [Transfer]?
    ) {
        if let best, path.count >= best.count { return }
        guard let index = order.firstIndex(where: { (nets[$0] ?? 0) != 0 }) else {
            if best == nil || path.count < best!.count || (path.count == best!.count && lexicographicallyLess(path, best!)) {
                best = path
            }
            return
        }
        let person = order[index]
        let value = nets[person] ?? 0
        guard index + 1 < order.count else { return }
        for other in order[(index + 1)...] {
            let otherValue = nets[other] ?? 0
            guard otherValue != 0, (value > 0) != (otherValue > 0) else { continue }
            let amount = min(abs(value), abs(otherValue))
            let transfer: Transfer
            var next = nets
            if value < 0 {
                // person owes, other is owed
                transfer = Transfer(from: person, to: other, amountMinor: amount)
                next[person] = value + amount
                next[other] = otherValue - amount
            } else {
                transfer = Transfer(from: other, to: person, amountMinor: amount)
                next[person] = value - amount
                next[other] = otherValue + amount
            }
            if next[person] == 0 { next[person] = 0 }
            if next[other] == 0 { next[other] = 0 }
            search(nets: next, order: order, path: path + [transfer], best: &best)
        }
    }

    private static func greedy(nets: [UUID?: Int64]) -> [Transfer] {
        var debtors = nets.filter { $0.value < 0 }.map { ($0.key, -$0.value) }.sorted { $0.1 > $1.1 }
        var creditors = nets.filter { $0.value > 0 }.map { ($0.key, $0.value) }.sorted { $0.1 > $1.1 }
        var result: [Transfer] = []
        var i = 0
        var j = 0
        while i < debtors.count && j < creditors.count {
            let pay = min(debtors[i].1, creditors[j].1)
            if pay > 0 {
                result.append(Transfer(from: debtors[i].0, to: creditors[j].0, amountMinor: pay))
            }
            debtors[i].1 -= pay
            creditors[j].1 -= pay
            if debtors[i].1 == 0 { i += 1 }
            if creditors[j].1 == 0 { j += 1 }
        }
        return result
    }

    private static func rank(_ id: UUID?, names: [UUID?: String]) -> String {
        if id == nil { return "0" }
        let name = names[id] ?? ""
        return "1-\(name)-\(id!.uuidString)"
    }

    private static func lexicographicallyLess(_ lhs: [Transfer], _ rhs: [Transfer]) -> Bool {
        let left = lhs.map { "\($0.from?.uuidString ?? "you")|\($0.to?.uuidString ?? "you")|\($0.amountMinor)" }
        let right = rhs.map { "\($0.from?.uuidString ?? "you")|\($0.to?.uuidString ?? "you")|\($0.amountMinor)" }
        return left.lexicographicallyPrecedes(right)
    }
}

enum SplitUPI {
    static let pattern = #"^[\w.\-]{2,256}@[\w]{2,64}$"#

    static func isValidID(_ raw: String) -> Bool {
        raw.range(of: pattern, options: .regularExpression) != nil
    }

    static func isEligible(currencyCode: String, upiID: String?, personOwesYou: Bool, amountMinor: Int64) -> Bool {
        guard currencyCode.uppercased() == "INR" else { return false }
        guard let upiID, isValidID(upiID) else { return false }
        guard personOwesYou, amountMinor > 0 else { return false }
        return true
    }

    /// Local UPI intent string. CashLens never opens it.
    static func payLink(vpa: String, name: String, amountMinor: Int64, note: String?) -> String? {
        guard isValidID(vpa), amountMinor > 0 else { return nil }
        let amount = String(format: "%.2f", Double(amountMinor) / 100.0)
        var parts = [
            "pa=\(encode(vpa))",
            "pn=\(encode(name))",
            "am=\(encode(amount))",
            "cu=INR"
        ]
        if let note, !note.isEmpty {
            parts.append("tn=\(encode(note))")
        }
        return "upi://pay?" + parts.joined(separator: "&")
    }

    private static func encode(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=?")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

enum SplitSanitizer {
    /// Drop broken split rows the same way a missing person is handled on delete:
    /// the missing share is added to your share so totals stay conservative.
    static func sanitize(
        expenses: [Expense],
        people: [Person],
        shares: [SplitShare],
        settlements: [Settlement],
        groups: [SplitGroup]
    ) -> (expenses: [Expense], shares: [SplitShare], settlements: [Settlement], groups: [SplitGroup]) {
        let expenseIDs = Set(expenses.map(\.id))
        let personIDs = Set(people.map(\.id))
        var keptShares = shares.filter { expenseIDs.contains($0.expenseID) }
        var updatedExpenses = expenses

        for index in updatedExpenses.indices {
            guard updatedExpenses[index].splitMode != nil else { continue }
            let expenseID = updatedExpenses[index].id
            var rows = keptShares.filter { $0.expenseID == expenseID }
            let missing = rows.filter { share in
                if let personID = share.personID { return !personIDs.contains(personID) }
                return false
            }
            if !missing.isEmpty {
                let added = missing.reduce(Int64(0)) { $0 + $1.amountMinor }
                rows.removeAll { share in
                    if let personID = share.personID { return !personIDs.contains(personID) }
                    return false
                }
                if let yours = rows.firstIndex(where: { $0.personID == nil }) {
                    rows[yours].amountMinor += added
                } else {
                    rows.append(SplitShare(expenseID: expenseID, personID: nil, amountMinor: added, sortIndex: 0))
                }
                keptShares.removeAll { $0.expenseID == expenseID }
                keptShares.append(contentsOf: rows)
                let yourShare = rows.first(where: { $0.personID == nil })?.amountMinor ?? added
                updatedExpenses[index].splitYourShareMinor = yourShare
            }
            if let payer = updatedExpenses[index].splitPayerPersonID, !personIDs.contains(payer) {
                // Payer missing: treat the bill as paid by you so the row stays usable.
                updatedExpenses[index].splitPayerPersonID = nil
            }
            if rows.isEmpty && missing.isEmpty {
                // Shares never arrived. Leave the split flags; importer may fill them later.
            }
        }

        let keptSettlements = settlements.filter { settlement in
            guard settlement.isValid else { return false }
            if let from = settlement.fromPersonID, !personIDs.contains(from) { return false }
            if let to = settlement.toPersonID, !personIDs.contains(to) { return false }
            return true
        }

        let keptGroups = groups.map { group -> SplitGroup in
            var copy = group
            copy.memberIDs = group.memberIDs.filter { personIDs.contains($0) }
            return copy
        }

        return (updatedExpenses, keptShares, keptSettlements, keptGroups)
    }
}
