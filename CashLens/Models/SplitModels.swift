import Foundation

enum SplitMode: String, Codable, CaseIterable, Identifiable {
    case equal
    case amount
    case percent
    case shares

    var id: String { rawValue }
}

/// Split fields stored on an expense. Nil `mode` means the row is not split.
struct SplitInfo: Codable, Equatable {
    var mode: SplitMode
    /// Nil means you paid.
    var payerPersonID: UUID?
    var yourShareMinor: Int64
    var groupID: UUID?
}

struct Person: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var colorIndex: Int
    var createdAt: Date
    var lastUsedAt: Date?
    var isArchived: Bool
    var mergedIntoID: UUID?
    var lastRemindedAt: Date?

    init(
        id: UUID = UUID(),
        name: String,
        colorIndex: Int = 0,
        createdAt: Date = Date(),
        lastUsedAt: Date? = nil,
        isArchived: Bool = false,
        mergedIntoID: UUID? = nil,
        lastRemindedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.colorIndex = colorIndex
        self.createdAt = createdAt
        self.lastUsedAt = lastUsedAt
        self.isArchived = isArchived
        self.mergedIntoID = mergedIntoID
        self.lastRemindedAt = lastRemindedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        colorIndex = try c.decodeIfPresent(Int.self, forKey: .colorIndex) ?? 0
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        lastUsedAt = try c.decodeIfPresent(Date.self, forKey: .lastUsedAt)
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        mergedIntoID = try c.decodeIfPresent(UUID.self, forKey: .mergedIntoID)
        lastRemindedAt = try c.decodeIfPresent(Date.self, forKey: .lastRemindedAt)
    }
}

struct SplitShare: Identifiable, Codable, Equatable {
    var id: UUID
    var expenseID: UUID
    /// Nil means you.
    var personID: UUID?
    var amountMinor: Int64
    var inputValue: Double?
    var sortIndex: Int

    init(
        id: UUID = UUID(),
        expenseID: UUID,
        personID: UUID?,
        amountMinor: Int64,
        inputValue: Double? = nil,
        sortIndex: Int = 0
    ) {
        self.id = id
        self.expenseID = expenseID
        self.personID = personID
        self.amountMinor = amountMinor
        self.inputValue = inputValue
        self.sortIndex = sortIndex
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        expenseID = try c.decode(UUID.self, forKey: .expenseID)
        personID = try c.decodeIfPresent(UUID.self, forKey: .personID)
        amountMinor = try c.decodeIfPresent(Int64.self, forKey: .amountMinor) ?? 0
        inputValue = try c.decodeIfPresent(Double.self, forKey: .inputValue)
        sortIndex = try c.decodeIfPresent(Int.self, forKey: .sortIndex) ?? 0
    }
}

struct Settlement: Identifiable, Codable, Equatable {
    var id: UUID
    /// Nil means you paid.
    var fromPersonID: UUID?
    /// Nil means you received.
    var toPersonID: UUID?
    var amountMinor: Int64
    var date: Date
    var note: String?
    var paymentMethod: String?
    var groupID: UUID?
    var createdAt: Date

    init(
        id: UUID = UUID(),
        fromPersonID: UUID?,
        toPersonID: UUID?,
        amountMinor: Int64,
        date: Date = Date(),
        note: String? = nil,
        paymentMethod: String? = nil,
        groupID: UUID? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.fromPersonID = fromPersonID
        self.toPersonID = toPersonID
        self.amountMinor = amountMinor
        self.date = date
        self.note = note
        self.paymentMethod = paymentMethod
        self.groupID = groupID
        self.createdAt = createdAt
    }

    var isValid: Bool {
        guard amountMinor > 0 else { return false }
        if fromPersonID == nil && toPersonID == nil { return false }
        if let fromPersonID, let toPersonID, fromPersonID == toPersonID { return false }
        return true
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        fromPersonID = try c.decodeIfPresent(UUID.self, forKey: .fromPersonID)
        toPersonID = try c.decodeIfPresent(UUID.self, forKey: .toPersonID)
        amountMinor = try c.decodeIfPresent(Int64.self, forKey: .amountMinor) ?? 0
        date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
        note = try c.decodeIfPresent(String.self, forKey: .note)
        paymentMethod = try c.decodeIfPresent(String.self, forKey: .paymentMethod)
        groupID = try c.decodeIfPresent(UUID.self, forKey: .groupID)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}

struct SplitGroup: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var emoji: String?
    var startDate: Date?
    var endDate: Date?
    /// Friend ids. You are always a member and are not stored here.
    var memberIDs: [UUID]
    var isArchived: Bool
    var simplifyDebts: Bool
    var createdAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        emoji: String? = "🧳",
        startDate: Date? = nil,
        endDate: Date? = nil,
        memberIDs: [UUID] = [],
        isArchived: Bool = false,
        simplifyDebts: Bool = true,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.startDate = startDate
        self.endDate = endDate
        self.memberIDs = memberIDs
        self.isArchived = isArchived
        self.simplifyDebts = simplifyDebts
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decode(String.self, forKey: .name)
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji)
        startDate = try c.decodeIfPresent(Date.self, forKey: .startDate)
        endDate = try c.decodeIfPresent(Date.self, forKey: .endDate)
        memberIDs = try c.decodeIfPresent([UUID].self, forKey: .memberIDs) ?? []
        isArchived = try c.decodeIfPresent(Bool.self, forKey: .isArchived) ?? false
        simplifyDebts = try c.decodeIfPresent(Bool.self, forKey: .simplifyDebts) ?? true
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
    }
}

struct SplitTemplateEntry: Codable, Equatable {
    var personID: UUID?
    var inputValue: Double?
    var sortIndex: Int
    var included: Bool

    init(personID: UUID?, inputValue: Double? = nil, sortIndex: Int, included: Bool = true) {
        self.personID = personID
        self.inputValue = inputValue
        self.sortIndex = sortIndex
        self.included = included
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        personID = try c.decodeIfPresent(UUID.self, forKey: .personID)
        inputValue = try c.decodeIfPresent(Double.self, forKey: .inputValue)
        sortIndex = try c.decodeIfPresent(Int.self, forKey: .sortIndex) ?? 0
        included = try c.decodeIfPresent(Bool.self, forKey: .included) ?? true
    }
}

/// In-memory editor state for the Split sheet. Not persisted directly.
struct SplitDraft: Equatable {
    var mode: SplitMode = .equal
    var payerPersonID: UUID?
    var groupID: UUID?
    var rows: [SplitDraftRow] = [SplitDraftRow(personID: nil, name: SplitStrings.you, included: true, sortIndex: 0, inputText: "", shares: 1)]

    var includedRows: [SplitDraftRow] { rows.filter(\.included) }
}

struct SplitDraftRow: Equatable, Identifiable {
    var id: UUID = UUID()
    /// Nil means you.
    var personID: UUID?
    var name: String
    var included: Bool
    var sortIndex: Int
    var inputText: String
    var shares: Int
}
