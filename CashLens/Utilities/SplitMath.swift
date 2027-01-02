import Foundation

/// Deterministic split allocation in integer minor units.
/// Remainder order is you first (when included), then friends by `sortIndex`.
enum SplitMath {
    struct Participant: Equatable {
        /// Nil means you.
        var personID: UUID?
        var sortIndex: Int
        /// Exact amount, percent, or share count, depending on mode.
        var inputValue: Double?
        var shares: Int

        init(personID: UUID?, sortIndex: Int, inputValue: Double? = nil, shares: Int = 1) {
            self.personID = personID
            self.sortIndex = sortIndex
            self.inputValue = inputValue
            self.shares = shares
        }
    }

    struct Allocation: Equatable {
        var personID: UUID?
        var sortIndex: Int
        var amountMinor: Int64
        var inputValue: Double?
    }

    static func minorUnits(_ amount: Double, digits: Int) -> Int64 {
        let rounded = MoneyFormat.rounded(amount, fractionDigits: digits)
        let scale = pow(10.0, Double(max(0, digits)))
        return Int64((rounded * scale).rounded())
    }

    static func amount(fromMinor minor: Int64, digits: Int) -> Double {
        let scale = pow(10.0, Double(max(0, digits)))
        guard scale > 0 else { return 0 }
        return Double(minor) / scale
    }

    /// Equal split. Extra minor units go to you first, then sortIndex.
    static func equal(totalMinor: Int64, participants: [Participant]) -> [Allocation] {
        let ordered = remainderOrder(participants)
        let n = ordered.count
        guard n > 0, totalMinor >= 0 else { return [] }
        let base = totalMinor / Int64(n)
        let extra = Int(totalMinor % Int64(n))
        return ordered.enumerated().map { index, person in
            Allocation(
                personID: person.personID,
                sortIndex: person.sortIndex,
                amountMinor: base + (index < extra ? 1 : 0),
                inputValue: nil
            )
        }
    }

    /// Largest remainder. Ties go to you first, then sortIndex.
    static func weighted(totalMinor: Int64, participants: [Participant], weights: [Int]) -> [Allocation] {
        precondition(participants.count == weights.count)
        let totalWeight = weights.reduce(0, +)
        guard totalWeight > 0, totalMinor >= 0, !participants.isEmpty else { return [] }

        var floors: [Int64] = []
        var fractions: [(index: Int, fraction: Int64, person: Participant)] = []
        var assigned: Int64 = 0
        for (index, person) in participants.enumerated() {
            let weight = max(0, weights[index])
            // floor(total * weight / totalWeight) without floating point.
            let rawNumerator = totalMinor * Int64(weight)
            let floorValue = rawNumerator / Int64(totalWeight)
            let remainder = rawNumerator % Int64(totalWeight)
            floors.append(floorValue)
            assigned += floorValue
            fractions.append((index, remainder, person))
        }
        var leftover = totalMinor - assigned
        let tieOrder = fractions.sorted { lhs, rhs in
            if lhs.fraction != rhs.fraction { return lhs.fraction > rhs.fraction }
            return remainderRank(lhs.person) < remainderRank(rhs.person)
        }
        var bonus = Array(repeating: Int64(0), count: participants.count)
        var cursor = 0
        while leftover > 0 && cursor < tieOrder.count {
            bonus[tieOrder[cursor].index] += 1
            leftover -= 1
            cursor += 1
        }
        // If leftover remains because every weight was zero, it cannot happen
        // when totalWeight > 0. Guard anyway by giving leftovers in remainder order.
        if leftover > 0 {
            let order = participants.enumerated().sorted { remainderRank($0.element) < remainderRank($1.element) }
            var i = 0
            while leftover > 0 {
                bonus[order[i % order.count].offset] += 1
                leftover -= 1
                i += 1
            }
        }
        return participants.enumerated().map { index, person in
            Allocation(
                personID: person.personID,
                sortIndex: person.sortIndex,
                amountMinor: floors[index] + bonus[index],
                inputValue: person.inputValue
            )
        }
    }

    static func shares(totalMinor: Int64, participants: [Participant]) -> [Allocation] {
        let active = participants.filter { $0.shares > 0 }
        let weights = active.map(\.shares)
        var allocated = weighted(totalMinor: totalMinor, participants: active, weights: weights)
        // People with zero shares stay in the result at zero so the editor can round-trip.
        let allocatedIDs = Set(allocated.map { ShareKey($0.personID) })
        for person in participants where person.shares <= 0 && !allocatedIDs.contains(ShareKey(person.personID)) {
            allocated.append(Allocation(personID: person.personID, sortIndex: person.sortIndex, amountMinor: 0, inputValue: 0))
        }
        return allocated
    }

    /// Percents are stored with up to two decimals. Weights are basis points.
    static func percent(totalMinor: Int64, participants: [Participant]) -> [Allocation]? {
        let basis = participants.map { person -> Int in
            let value = person.inputValue ?? 0
            return Int((value * 100).rounded())
        }
        guard basis.reduce(0, +) == 10_000 else { return nil }
        guard basis.allSatisfy({ $0 >= 0 && $0 <= 10_000 }) else { return nil }
        return weighted(totalMinor: totalMinor, participants: participants, weights: basis)
    }

    static func exact(totalMinor: Int64, participants: [Participant], digits: Int) -> [Allocation]? {
        var allocations: [Allocation] = []
        var sum: Int64 = 0
        for person in participants {
            let value = person.inputValue ?? 0
            guard value >= 0 else { return nil }
            let minor = minorUnits(value, digits: digits)
            sum += minor
            allocations.append(Allocation(personID: person.personID, sortIndex: person.sortIndex, amountMinor: minor, inputValue: value))
        }
        guard sum == totalMinor else { return nil }
        return allocations
    }

    static func allocate(mode: SplitMode, totalMinor: Int64, participants: [Participant], digits: Int) -> [Allocation]? {
        switch mode {
        case .equal:
            let rows = equal(totalMinor: totalMinor, participants: participants)
            return rows.isEmpty ? nil : rows
        case .shares:
            guard participants.contains(where: { $0.shares > 0 }) else { return nil }
            guard participants.allSatisfy({ (0...99).contains($0.shares) }) else { return nil }
            let rows = shares(totalMinor: totalMinor, participants: participants)
            return rows.reduce(Int64(0)) { $0 + $1.amountMinor } == totalMinor ? rows : nil
        case .percent:
            return percent(totalMinor: totalMinor, participants: participants)
        case .amount:
            return exact(totalMinor: totalMinor, participants: participants, digits: digits)
        }
    }

    /// Who received an extra minor unit in an equal split, if anyone.
    static func equalRemainderReceiver(totalMinor: Int64, participants: [Participant]) -> Participant? {
        let ordered = remainderOrder(participants)
        guard !ordered.isEmpty else { return nil }
        let extra = Int(totalMinor % Int64(ordered.count))
        guard extra > 0 else { return nil }
        return ordered[0]
    }

    private static func remainderOrder(_ participants: [Participant]) -> [Participant] {
        participants.sorted { remainderRank($0) < remainderRank($1) }
    }

    /// You first, then ascending sortIndex.
    private static func remainderRank(_ person: Participant) -> Int {
        person.personID == nil ? -1 : person.sortIndex
    }

    private struct ShareKey: Hashable {
        var id: UUID?
        init(_ id: UUID?) { self.id = id }
    }
}
