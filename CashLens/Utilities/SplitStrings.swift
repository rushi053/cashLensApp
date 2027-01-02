import Foundation

/// Every user-facing split string lives here so Legal Desk and Taste Check
/// can review one list. Keys match spec-v1 §11.1, plus the extra labels the
/// screens need. Do not inline split copy in views.
enum SplitStrings {
    // Spec §11.1
    static let pill = "Split"
    static let title = "Split expense"
    static let paidBy = "Paid by"
    static let paidByYou = "You"
    static let paidByFriend = "A friend"
    static let people = "People"
    static let addPerson = "Add person"
    static let fromContacts = "From Contacts"
    static let modeEqual = "Equally"
    static let modeAmount = "Amounts"
    static let modePercent = "Percent"
    static let modeShares = "Shares"
    static let overAmountSuffix = "over"
    static let leftPercentSuffix = "left"
    static let doneAll = "All assigned"
    static let previewYou = "Your share"
    static let needAmount = "Enter an amount first"
    static let remove = "Remove split"
    static let splitsTitle = "Splits"
    static let owedToYou = "You're owed"
    static let youOwe = "You owe"
    static let allSettled = "All settled up"
    static let peopleSegment = "People"
    static let tripsSegment = "Trips"
    static let emptyTitle = "Split bills with friends"
    static let emptyBody = "Split any expense and CashLens keeps track of who owes whom. Only you need the app."
    static let emptyCTA = "Split an expense"
    static let settled = "Settled up"
    static let settleTitle = "Settle up"
    static let settleUndo = "Settlement recorded · Undo"
    static let remindButton = "Remind"
    static let remindTitle = "Reminder"
    static let remindUPIToggle = "Include UPI pay link"
    static let remindUPINote = "Anyone you send this to can see your UPI ID. CashLens can't see or confirm payments."
    static let remindUPISetup = "Add your UPI ID"
    static let remindShare = "Share"
    static let remindFooter = "CashLens only prepares the text. You choose where it goes, and nothing is sent by the app."
    static let deleteArchive = "Archive"
    static let deleteSettle = "Settle up first"
    static let deleteAnyway = "Delete anyway"
    static let tripNew = "New trip"
    static let tripBalances = "Balances"
    static let tripSimplify = "Simplify"
    static let tripSettle = "Settle up"
    static let tripSimplifyNote = "Fewest payments. Nobody's balance changes."
    static let tripShare = "Share summary"
    static let tripArchive = "Archive trip"
    static let billSplit = "Split this bill"
    static let todaySplits = "Splits"
    static let activityBadge = "Split"

    // Extra labels used by the screens
    static let you = "You"
    static let namePlaceholder = "Name"
    static let done = "Done"
    static let cancel = "Cancel"
    static let save = "Save"
    static let rename = "Rename"
    static let merge = "Merge with another person"
    static let restore = "Restore"
    static let archived = "Archived"
    static let noBalance = "No balance"
    static let history = "History"
    static let noHistory = "Nothing split with this person yet."
    static let includeYou = "Include you"
    static let pickFriend = "Who paid?"
    static let addToTrip = "Add to trip"
    static let noTrip = "No trip"
    static let upiTitle = "Your UPI ID"
    static let upiPlaceholder = "name@bank"
    static let upiInvalid = "Enter a UPI ID like name@bank."
    static let markReminded = "Mark as reminded"
    static let date = "Date"
    static let note = "Note"
    static let paymentMethod = "Payment method"
    static let amount = "Amount"
    static let swapDirection = "Swap who paid"
    static let editSettlement = "Edit settlement"
    static let deleteSettlement = "Delete settlement"
    static let applyToTrip = "Apply to trip"
    static let allBalances = "All balances"
    static let tripName = "Trip name"
    static let tripEmoji = "Emoji"
    static let tripMembers = "Members"
    static let tripDates = "Dates"
    static let startDate = "Starts"
    static let endDate = "Ends"
    static let activeTrips = "Active"
    static let archivedTrips = "Archived"
    static let noTripsTitle = "No trips yet"
    static let noTripsBody = "Group a trip's expenses and see the fewest payments that settle everyone."
    static let addExpense = "Add expense"
    static let editTrip = "Edit trip"
    static let simplifyDebts = "Fewest payments"
    static let personPaysPerson = "Record a payment between friends"
    static let deletedPerson = "Deleted person"
    static let splitLikeOriginal = "Split like the original"
    static let refundSplitNote = "This refund follows the original split. Each person's balance moves back by their share."
    static let linkedRefundsUpdated = "Linked refunds were updated to match this split."
    static let manageSplitsSubtitle = "Who owes whom"
    static let todayCardOpen = "Open balances"
    static let sharesEachSuffix = "each"
    static let percentDone = "100%"
    static let includeInSplit = "Included"
    static let excludedFromSplit = "Not included"
    static let recentPeople = "Recent"
    static let duplicateAdd = "Add anyway"
    static let nameRequired = "Enter a name."
    static let nobodyIncluded = "Include at least one person."
    static let fixRemainder = "Assign the full amount before saving."
    static let currencyNote = "Amounts use your app currency."
    static let privacyNote = "Names are saved on this phone and in your iPhone backups. CashLens shares them only in reminders or backups you send."
    static let ofFullBill = "of"
    static let youPaid = "You paid"
    static let friendPaid = "paid"
    static let shareOf = "share"
    static let tripBalanceYouOwed = "You are owed"
    static let tripBalanceYouOwe = "You owe"
    static let tripSettled = "Settled up"
    static let suggestedPayments = "Suggested payments"
    static let noSuggestions = "Nothing left to pay."
    static let unarchiveTrip = "Restore trip"
    static let billSplitHint = "Each time this bill is logged, it is split the same way."
    static let reminderTheyOwe = "Hi {name}, just a reminder: your share for {title} on {date} was {amount}, and it's {balance} all together. Thanks!"
    static let reminderTrip = "Hi {name}, here's where {trip} landed: your balance is {amount}. Easiest way to settle: {payments}. Thanks!"
    static let remindedPrefix = "Reminded"
    static let splitOffA11y = "Split, off"
    static let paymentBetween = "paid"
    static let recordPayment = "Record payment"
    static let whoPaid = "Who paid"
    static let whoReceived = "Who received"
    static let tripsLocked = "Trips are part of Pro."
    static let exportShareNote = "Your share"
    static let fullBill = "Full bill"

    static func pillOnYou(names: String, share: String, owed: String) -> String {
        "Split with \(names) · your share \(share) · \(owed) owed to you"
    }

    static func pillOnFriend(name: String, share: String, owe: String) -> String {
        "Paid by \(name) · your share \(share) · you owe \(owe)"
    }

    static func duplicate(_ name: String) -> String {
        "\(name) is already in your list. Add another \(name)?"
    }

    static func leftAmount(_ amount: String) -> String { "\(amount) left to assign" }
    static func overAmount(_ amount: String) -> String { "\(amount) over" }
    static func leftPercent(_ percent: String) -> String { "\(percent) left" }
    static func overPercent(_ percent: String) -> String { "\(percent) over" }

    static func equalEach(total: String, count: Int, each: String) -> String {
        "\(total) ÷ \(count) = \(each) each"
    }

    static func remainder(_ amount: String, name: String) -> String {
        "\(amount) extra goes to \(name)"
    }

    static func sharesLine(count: Int, each: String) -> String {
        "\(count) shares · \(each) each"
    }

    static func owesYou(name: String, amount: String) -> String {
        "\(name) owes you \(amount)"
    }

    static func youOwe(name: String, amount: String) -> String {
        "You owe \(name) \(amount)"
    }

    static func paidYou(_ name: String) -> String { "\(name) paid you" }
    static func youPaid(_ name: String) -> String { "You paid \(name)" }

    static func settleOver(amount: String, name: String, over: String) -> String {
        "This is \(amount) more than \(name) owes you. \(name) will owe you nothing and you'll owe \(name) \(over)."
    }

    static func settleOverYouOwe(amount: String, name: String, over: String) -> String {
        "This is \(amount) more than you owe \(name). You'll owe \(name) nothing and \(name) will owe you \(over)."
    }

    static func reminded(_ date: String) -> String { "Reminded \(date)" }

    static func deleteOpenOwes(name: String, amount: String) -> String {
        "\(name) still owes you \(amount)."
    }

    static func deleteOpenYouOwe(name: String, amount: String) -> String {
        "You still owe \(name) \(amount)."
    }

    static func deleteEffect(_ amount: String) -> String {
        "\(amount) will count as your spending."
    }

    static func tripPays(from: String, to: String, amount: String) -> String {
        // "You" is a label elsewhere. After "pays" it sits mid-sentence.
        let recipient = to == you ? "you" : to
        return "\(from) pays \(recipient) \(amount)"
    }

    static func personPaid(name: String, amount: String) -> String {
        "\(name) paid \(amount)"
    }

    static func historyYouPaid(amount: String, name: String, share: String) -> String {
        "You paid \(amount) · \(name)'s share \(share)"
    }

    static func historyFriendPaid(name: String, share: String) -> String {
        "\(name) paid · your share \(share)"
    }

    static func settlementLine(from: String, to: String, amount: String) -> String {
        "\(from) paid \(to) \(amount)"
    }

    static func splitWithA11y(count: Int, share: String) -> String {
        "Split with \(count) people, your share \(share)"
    }

    static func reminderMessage(name: String, title: String, date: String, amount: String, balance: String) -> String {
        "Hi \(name), just a reminder: your share for \(title) on \(date) was \(amount), and it's \(balance) all together. Thanks!"
    }

    static func tripReminder(name: String, trip: String, amount: String, payments: String) -> String {
        "Hi \(name), here's where \(trip) landed: your balance is \(amount). Easiest way to settle: \(payments). Thanks!"
    }

    /// Flat list for the Legal and Taste review export.
    static var reviewCatalog: [(key: String, value: String)] {
        [
            ("split.pill", pill),
            ("split.pill.on.you", "Split with {names} · your share {amount} · {owed} owed to you"),
            ("split.pill.on.friend", "Paid by {name} · your share {amount} · you owe {owed}"),
            ("split.title", title),
            ("split.paidBy", paidBy),
            ("split.paidBy.you", paidByYou),
            ("split.paidBy.friend", paidByFriend),
            ("split.people", people),
            ("split.addPerson", addPerson),
            ("split.fromContacts", fromContacts),
            ("split.duplicate", "{name} is already in your list. Add another {name}?"),
            ("split.mode.equal", modeEqual),
            ("split.mode.amount", modeAmount),
            ("split.mode.percent", modePercent),
            ("split.mode.shares", modeShares),
            ("split.left.amount", "{amount} left to assign"),
            ("split.over.amount", "{amount} over"),
            ("split.left.percent", "{percent} left"),
            ("split.done.all", doneAll),
            ("split.equal.each", "{total} ÷ {n} = {amount} each"),
            ("split.remainder", "{amount} extra goes to {name}"),
            ("split.preview.you", previewYou),
            ("split.needAmount", needAmount),
            ("split.remove", remove),
            ("splits.title", splitsTitle),
            ("splits.owedToYou", owedToYou),
            ("splits.youOwe", youOwe),
            ("splits.allSettled", allSettled),
            ("splits.people", peopleSegment),
            ("splits.trips", tripsSegment),
            ("splits.empty.title", emptyTitle),
            ("splits.empty.body", emptyBody),
            ("splits.empty.cta", emptyCTA),
            ("person.owesYou", "{name} owes you {amount}"),
            ("person.youOwe", "You owe {name} {amount}"),
            ("person.settled", settled),
            ("settle.title", settleTitle),
            ("settle.paidYou", "{name} paid you"),
            ("settle.youPaid", "You paid {name}"),
            ("settle.over", "This is {amount} more than {name} owes you. {name} will owe you nothing and you'll owe {name} {over}."),
            ("settle.undo", settleUndo),
            ("remind.button", remindButton),
            ("remind.title", remindTitle),
            ("remind.template", reminderTheyOwe),
            ("remind.upi.toggle", remindUPIToggle),
            ("remind.upi.note", remindUPINote),
            ("remind.upi.setup", remindUPISetup),
            ("remind.share", remindShare),
            ("remind.footer", remindFooter),
            ("remind.done", "Reminded {date}"),
            ("person.delete.open", "{name} still owes you {amount}."),
            ("person.delete.archive", deleteArchive),
            ("person.delete.settle", deleteSettle),
            ("person.delete.anyway", deleteAnyway),
            ("person.delete.effect", "{amount} will count as your spending."),
            ("trip.new", tripNew),
            ("trip.balances", tripBalances),
            ("trip.simplify", tripSimplify),
            ("trip.settle", tripSettle),
            ("trip.simplify.note", tripSimplifyNote),
            ("trip.pays", "{from} pays {to} {amount}"),
            ("trip.share", tripShare),
            ("trip.archive", tripArchive),
            ("bill.split", billSplit),
            ("today.splits", todaySplits),
            ("activity.badge", activityBadge),
            ("split.you", you),
            ("split.name", namePlaceholder),
            ("split.done", done),
            ("split.cancel", cancel),
            ("split.save", save),
            ("person.rename", rename),
            ("person.merge", merge),
            ("person.restore", restore),
            ("splits.archived", archived),
            ("splits.noBalance", noBalance),
            ("person.history", history),
            ("person.noHistory", noHistory),
            ("split.includeYou", includeYou),
            ("split.pickFriend", pickFriend),
            ("split.addToTrip", addToTrip),
            ("split.noTrip", noTrip),
            ("upi.title", upiTitle),
            ("upi.placeholder", upiPlaceholder),
            ("upi.invalid", upiInvalid),
            ("remind.mark", markReminded),
            ("settle.date", date),
            ("settle.note", note),
            ("settle.method", paymentMethod),
            ("settle.amount", amount),
            ("settle.swap", swapDirection),
            ("settle.edit", editSettlement),
            ("settle.delete", deleteSettlement),
            ("settle.applyTrip", applyToTrip),
            ("settle.allBalances", allBalances),
            ("trip.name", tripName),
            ("trip.emoji", tripEmoji),
            ("trip.members", tripMembers),
            ("trip.dates", tripDates),
            ("trip.start", startDate),
            ("trip.end", endDate),
            ("trip.active", activeTrips),
            ("trip.archived", archivedTrips),
            ("trip.empty.title", noTripsTitle),
            ("trip.empty.body", noTripsBody),
            ("trip.addExpense", addExpense),
            ("trip.edit", editTrip),
            ("trip.simplifyDebts", simplifyDebts),
            ("trip.personPayment", personPaysPerson),
            ("person.deleted", deletedPerson),
            ("refund.splitLikeOriginal", splitLikeOriginal),
            ("refund.splitNote", refundSplitNote),
            ("split.linkedRefundsUpdated", linkedRefundsUpdated),
            ("splits.manageSubtitle", manageSplitsSubtitle),
            ("today.splits.open", todayCardOpen),
            ("split.nobody", nobodyIncluded),
            ("split.fixRemainder", fixRemainder),
            ("split.currencyNote", currencyNote),
            ("split.privacy", privacyNote),
            ("activity.of", ofFullBill),
            ("trip.youAreOwed", tripBalanceYouOwed),
            ("trip.youOwe", tripBalanceYouOwe),
            ("trip.settled", tripSettled),
            ("trip.suggested", suggestedPayments),
            ("trip.noSuggestions", noSuggestions),
            ("trip.restore", unarchiveTrip),
            ("bill.splitHint", billSplitHint),
            ("remind.tripTemplate", reminderTrip),
            ("split.a11y.off", splitOffA11y),
            ("trip.recordPayment", recordPayment),
            ("trip.whoPaid", whoPaid),
            ("trip.whoReceived", whoReceived),
            ("trip.locked", tripsLocked),
            ("export.yourShare", exportShareNote),
            ("export.fullBill", fullBill),
            ("split.nameRequired", nameRequired),
            ("settle.over.youOwe", "This is {amount} more than you owe {name}. You'll owe {name} nothing and {name} will owe you {over}."),
            ("person.delete.youOwe", "You still owe {name} {amount}."),
            ("history.youPaid", "You paid {amount} · {name}'s share {share}"),
            ("history.friendPaid", "{name} paid · your share {share}"),
            ("settlement.line", "{from} paid {to} {amount}"),
            ("split.a11y.on", "Split with {n} people, your share {amount}"),
            ("split.sharesLine", "{n} shares · {amount} each"),
            ("split.duplicateAdd", duplicateAdd),
            ("split.recent", recentPeople),
            ("split.included", includeInSplit),
            ("split.excluded", excludedFromSplit)
        ]
    }
}

/// Trip access. Basic splitting stays free either way.
/// Creating a trip, and adding an expense to a trip, follow `tripsUnlocked`.
/// Existing trips are never deleted or hidden by this check.
enum SplitAccess {
    /// Default is free. Set to false only when trips move behind Pro.
    static let tripsDefaultToFree = true

    static func tripsUnlocked(isPro: Bool) -> Bool {
        tripsDefaultToFree || isPro
    }

    static func canCreateTrip(isPro: Bool) -> Bool {
        tripsUnlocked(isPro: isPro)
    }

    /// Keeping an expense on the trip it already belongs to stays allowed
    /// after Pro lapses. Moving it onto a trip, or onto a different trip,
    /// needs Pro.
    static func canAssignExpense(to groupID: UUID?, existingGroupID: UUID?, isPro: Bool) -> Bool {
        guard let groupID else { return true }
        if groupID == existingGroupID { return true }
        return tripsUnlocked(isPro: isPro)
    }
}
