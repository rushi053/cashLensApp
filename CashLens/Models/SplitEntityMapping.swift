import CoreData
import Foundation

extension PersonEntity {
    func toPerson() -> Person {
        Person(
            id: id ?? UUID(),
            name: name ?? "",
            colorIndex: Int(colorIndex),
            createdAt: createdAt ?? Date(),
            lastUsedAt: lastUsedAt,
            isArchived: isArchived,
            mergedIntoID: mergedIntoID,
            lastRemindedAt: lastRemindedAt
        )
    }

    func apply(_ person: Person) {
        id = person.id
        name = person.name
        colorIndex = Int16(person.colorIndex)
        createdAt = person.createdAt
        lastUsedAt = person.lastUsedAt
        isArchived = person.isArchived
        mergedIntoID = person.mergedIntoID
        lastRemindedAt = person.lastRemindedAt
    }
}

extension SplitShareEntity {
    func toShare() -> SplitShare {
        SplitShare(
            id: id ?? UUID(),
            expenseID: expenseID ?? UUID(),
            personID: personID,
            amountMinor: amountMinor,
            inputValue: inputValue?.doubleValue,
            sortIndex: Int(sortIndex)
        )
    }

    func apply(_ share: SplitShare) {
        id = share.id
        expenseID = share.expenseID
        personID = share.personID
        amountMinor = share.amountMinor
        inputValue = share.inputValue.map { NSNumber(value: $0) }
        sortIndex = Int16(share.sortIndex)
    }
}

extension SettlementEntity {
    func toSettlement() -> Settlement {
        Settlement(
            id: id ?? UUID(),
            fromPersonID: fromPersonID,
            toPersonID: toPersonID,
            amountMinor: amountMinor,
            date: date ?? Date(),
            note: note,
            paymentMethod: paymentMethod,
            groupID: groupID,
            createdAt: createdAt ?? Date()
        )
    }

    func apply(_ settlement: Settlement) {
        id = settlement.id
        fromPersonID = settlement.fromPersonID
        toPersonID = settlement.toPersonID
        amountMinor = settlement.amountMinor
        date = settlement.date
        note = settlement.note
        paymentMethod = settlement.paymentMethod
        groupID = settlement.groupID
        createdAt = settlement.createdAt
    }
}

extension SplitGroupEntity {
    func toGroup() -> SplitGroup {
        let members: [UUID]
        if let array = memberIDs as? [UUID] {
            members = array
        } else if let array = memberIDs as? NSArray {
            members = array.compactMap { $0 as? UUID }
        } else {
            members = []
        }
        return SplitGroup(
            id: id ?? UUID(),
            name: name ?? "",
            emoji: emoji,
            startDate: startDate,
            endDate: endDate,
            memberIDs: members,
            isArchived: isArchived,
            simplifyDebts: simplifyDebts,
            createdAt: createdAt ?? Date()
        )
    }

    func apply(_ group: SplitGroup) {
        id = group.id
        name = group.name
        emoji = group.emoji
        startDate = group.startDate
        endDate = group.endDate
        memberIDs = group.memberIDs as NSArray
        isArchived = group.isArchived
        simplifyDebts = group.simplifyDebts
        createdAt = group.createdAt
    }
}
