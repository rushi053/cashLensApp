import CoreData
import Foundation
import Testing
@testable import CashLens

struct SplitMathTests {
    private let you = SplitMath.Participant(personID: nil, sortIndex: 0)
    private func friend(_ index: Int) -> SplitMath.Participant {
        SplitMath.Participant(personID: UUID(), sortIndex: index)
    }

    @Test func equalSplitSumsToTheTotalForTwoThroughTen() {
        for n in 2...10 {
            var people = [you]
            for i in 1..<n { people.append(friend(i)) }
            let rows = SplitMath.equal(totalMinor: 10_000, participants: people)
            #expect(rows.reduce(0) { $0 + $1.amountMinor } == 10_000)
            #expect(rows.allSatisfy { $0.amountMinor >= 0 })
        }
    }

    @Test func equalRemainderGoesToYouFirst() {
        let priya = friend(1)
        let arun = friend(2)
        let rows = SplitMath.equal(totalMinor: 10_000, participants: [you, priya, arun])
        // 10000 / 3 = 3333 remainder 1. You get the extra minor unit.
        #expect(rows.first { $0.personID == nil }?.amountMinor == 3334)
        #expect(rows.first { $0.personID == priya.personID }?.amountMinor == 3333)
        #expect(SplitMath.equalRemainderReceiver(totalMinor: 10_000, participants: [you, priya, arun])?.personID == nil)
    }

    @Test func zeroDecimalAndThreeDecimalCurrenciesStayExact() {
        let people = [you, friend(1), friend(2)]
        let yen = SplitMath.equal(totalMinor: 1000, participants: people)
        #expect(yen.reduce(0) { $0 + $1.amountMinor } == 1000)
        let kwd = SplitMath.equal(totalMinor: 1000, participants: people)
        #expect(kwd.reduce(0) { $0 + $1.amountMinor } == 1000)
        #expect(SplitMath.minorUnits(1.000, digits: 3) == 1000)
        #expect(SplitMath.minorUnits(1000, digits: 0) == 1000)
        #expect(Expense.Currency(rawValue: "MGA")?.fractionDigits == 1)
    }

    @Test func sharesAndPercentsUseLargestRemainder() {
        let a = friend(1)
        let b = friend(2)
        let shareRows = SplitMath.shares(
            totalMinor: 10_000,
            participants: [
                SplitMath.Participant(personID: nil, sortIndex: 0, shares: 2),
                SplitMath.Participant(personID: a.personID, sortIndex: 1, shares: 1),
                SplitMath.Participant(personID: b.personID, sortIndex: 2, shares: 1)
            ]
        )
        #expect(shareRows.reduce(0) { $0 + $1.amountMinor } == 10_000)
        #expect(shareRows.first { $0.personID == nil }?.amountMinor == 5000)

        let zero = SplitMath.shares(
            totalMinor: 900,
            participants: [
                SplitMath.Participant(personID: nil, sortIndex: 0, shares: 0),
                SplitMath.Participant(personID: a.personID, sortIndex: 1, shares: 1),
                SplitMath.Participant(personID: b.personID, sortIndex: 2, shares: 1)
            ]
        )
        #expect(zero.first { $0.personID == nil }?.amountMinor == 0)
        #expect(zero.reduce(0) { $0 + $1.amountMinor } == 900)

        let percents = SplitMath.percent(
            totalMinor: 10_000,
            participants: [
                SplitMath.Participant(personID: nil, sortIndex: 0, inputValue: 33.33),
                SplitMath.Participant(personID: a.personID, sortIndex: 1, inputValue: 33.33),
                SplitMath.Participant(personID: b.personID, sortIndex: 2, inputValue: 33.34)
            ]
        )
        #expect(percents?.reduce(0) { $0 + $1.amountMinor } == 10_000)
    }

    @Test func exactAmountsMustMatchTheTotal() {
        let priya = friend(1)
        let ok = SplitMath.exact(
            totalMinor: 2400,
            participants: [
                SplitMath.Participant(personID: nil, sortIndex: 0, inputValue: 8),
                SplitMath.Participant(personID: priya.personID, sortIndex: 1, inputValue: 16)
            ],
            digits: 2
        )
        #expect(ok?.reduce(0) { $0 + $1.amountMinor } == 2400)
        let bad = SplitMath.exact(
            totalMinor: 2400,
            participants: [
                SplitMath.Participant(personID: nil, sortIndex: 0, inputValue: 8),
                SplitMath.Participant(personID: priya.personID, sortIndex: 1, inputValue: 15)
            ],
            digits: 2
        )
        #expect(bad == nil)
    }

    @Test func randomWeightsAlwaysSumToTheTotal() {
        var generator = SystemRandomNumberGenerator()
        for _ in 0..<40 {
            let total = Int64.random(in: 1...50_000, using: &generator)
            let count = Int.random(in: 1...6, using: &generator)
            var people: [SplitMath.Participant] = []
            for i in 0..<count {
                people.append(SplitMath.Participant(personID: i == 0 ? nil : UUID(), sortIndex: i, shares: Int.random(in: 1...5, using: &generator)))
            }
            let rows = SplitMath.shares(totalMinor: total, participants: people)
            #expect(rows.reduce(0) { $0 + $1.amountMinor } == total)
            #expect(rows.allSatisfy { $0.amountMinor >= 0 })
        }
    }
}

struct SplitAccountingTests {
    @Test func unsplitPersonalAmountIsExactlySignedAmount() {
        let expense = Expense(title: "Tea", amount: 4.5, currency: .usd, date: Date(), category: .food)
        #expect(expense.personalSignedAmount == expense.signedAmount)
        var refund = expense
        refund.isRefund = true
        #expect(refund.personalSignedAmount == refund.signedAmount)
        #expect(refund.personalSignedAmount == -4.5)
    }

    @Test func splitPersonalAmountIsYourShare() {
        var expense = Expense(title: "Dinner", amount: 2400, currency: .inr, date: Date(), category: .food)
        expense.splitMode = .equal
        expense.splitYourShareMinor = 80_000
        #expect(expense.personalSignedAmount == 800)
        #expect(expense.signedAmount == 2400)
        expense.isRefund = true
        #expect(expense.personalSignedAmount == -800)
    }

    @Test func totalsStayIdenticalWhenNobodySplits() {
        let rows = [
            Expense(title: "A", amount: 10, currency: .usd, date: Date(), category: .food),
            Expense(title: "B", amount: 3, currency: .usd, date: Date(), category: .food, isRefund: true)
        ]
        let before = rows.reduce(0.0) { $0 + $1.signedAmount }
        #expect(rows.netTotal() == before)
        #expect(before == 7)
    }

    @Test func youPaidAndFriendPaidBalances() {
        let priya = Person(name: "Priya")
        var dinner = Expense(title: "Dinner", amount: 30, currency: .usd, date: Date(), category: .food)
        dinner.splitMode = .equal
        dinner.splitYourShareMinor = 1000
        let shares = [
            SplitShare(expenseID: dinner.id, personID: nil, amountMinor: 1000, sortIndex: 0),
            SplitShare(expenseID: dinner.id, personID: priya.id, amountMinor: 2000, sortIndex: 1)
        ]
        let youPaid = SplitBalances.Snapshot(expenses: [dinner], shares: shares, settlements: [], people: [priya])
        #expect(SplitBalances.balance(for: priya.id, in: youPaid, digits: 2) == 2000)

        dinner.splitPayerPersonID = priya.id
        let friendPaid = SplitBalances.Snapshot(expenses: [dinner], shares: shares, settlements: [], people: [priya])
        #expect(SplitBalances.balance(for: priya.id, in: friendPaid, digits: 2) == -1000)
    }

    @Test func partialAndOverSettlementMoveTheBalance() {
        let priya = Person(name: "Priya")
        var dinner = Expense(title: "Dinner", amount: 20, currency: .usd, date: Date(), category: .food)
        dinner.splitMode = .equal
        dinner.splitYourShareMinor = 1000
        let shares = [
            SplitShare(expenseID: dinner.id, personID: nil, amountMinor: 1000, sortIndex: 0),
            SplitShare(expenseID: dinner.id, personID: priya.id, amountMinor: 1000, sortIndex: 1)
        ]
        let partial = Settlement(fromPersonID: priya.id, toPersonID: nil, amountMinor: 400)
        let snap = SplitBalances.Snapshot(expenses: [dinner], shares: shares, settlements: [partial], people: [priya])
        #expect(SplitBalances.balance(for: priya.id, in: snap, digits: 2) == 600)
        let over = Settlement(fromPersonID: priya.id, toPersonID: nil, amountMinor: 1500)
        let overSnap = SplitBalances.Snapshot(expenses: [dinner], shares: shares, settlements: [over], people: [priya])
        #expect(SplitBalances.balance(for: priya.id, in: overSnap, digits: 2) == -500)
        #expect(dinner.personalSignedAmount == 10)
    }

    @Test func linkedRefundShrinksWhatAFriendOwes() {
        let priya = Person(name: "Priya")
        var dinner = Expense(title: "Dinner", amount: 20, currency: .usd, date: Date(), category: .food)
        dinner.splitMode = .equal
        dinner.splitYourShareMinor = 1000
        var refund = Expense(title: "Refund", amount: 10, currency: .usd, date: Date(), category: .food, isRefund: true, refundOfExpenseID: dinner.id)
        refund.splitMode = .equal
        refund.splitYourShareMinor = 500
        let shares = [
            SplitShare(expenseID: dinner.id, personID: nil, amountMinor: 1000, sortIndex: 0),
            SplitShare(expenseID: dinner.id, personID: priya.id, amountMinor: 1000, sortIndex: 1),
            SplitShare(expenseID: refund.id, personID: nil, amountMinor: 500, sortIndex: 0),
            SplitShare(expenseID: refund.id, personID: priya.id, amountMinor: 500, sortIndex: 1)
        ]
        let snap = SplitBalances.Snapshot(expenses: [dinner, refund], shares: shares, settlements: [], people: [priya])
        #expect(SplitBalances.balance(for: priya.id, in: snap, digits: 2) == 500)
        #expect([dinner, refund].netTotal() == 5)
    }
}

struct SplitBackupTests {
    @Test func unsplitExpenseJSONHasNoSplitKeys() throws {
        let expense = Expense(title: "Tea", amount: 4, currency: .usd, date: Date(timeIntervalSince1970: 0), category: .food)
        let data = try JSONEncoder().encode(expense)
        let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        #expect(object?["splitMode"] == nil)
        #expect(object?["splitFullAmount"] == nil)
        #expect(object?["amount"] as? Double == 4)
    }

    @Test func exportWritesYourShareAndImportRestoresTheFullBill() throws {
        var expense = Expense(title: "Dinner", amount: 30, currency: .usd, date: Date(timeIntervalSince1970: 100), category: .food)
        expense.splitMode = .equal
        expense.splitYourShareMinor = 1000
        var bundle = BackupBundle(
            schema: .current(),
            data: BackupBundle.Payload(expenses: [expense], subscriptions: [], customCategories: [], budgets: [], deletedDefaultCategories: []),
            preferences: .empty
        )
        bundle = BackupExporter.preparedForExport(bundle)
        #expect(bundle.data.expenses[0].amount == 10)
        #expect(bundle.data.expenses[0].splitFullAmount == 30)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(bundle)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(BackupBundle.self, from: data)
        #expect(decoded.data.expenses[0].amount == 30)
        #expect(decoded.schema.version == "2.1")
        #expect(decoded.schema.minimumReaderVersion == "2.0")
    }

    @Test func olderBackupWithoutSplitKeysStillDecodes() throws {
        let json = """
        {"id":"11111111-1111-1111-1111-111111111111","title":"Tea","amount":4.5,"currency":"USD","date":"2027-01-01T00:00:00Z","category":"Food","isFromSubscription":false,"isRefund":false}
        """.data(using: .utf8)!
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let expense = try decoder.decode(Expense.self, from: json)
        #expect(expense.splitMode == nil)
        #expect(expense.personalSignedAmount == 4.5)
    }

    @Test func twoThreeReaderSeesYourShare() throws {
        var expense = Expense(title: "Dinner", amount: 30, currency: .usd, date: Date(), category: .food)
        expense.splitMode = .equal
        expense.splitYourShareMinor = 1000
        var bundle = BackupBundle(
            schema: .current(),
            data: BackupBundle.Payload(expenses: [expense], subscriptions: [], customCategories: [], budgets: [], deletedDefaultCategories: []),
            preferences: .empty
        )
        bundle = BackupExporter.preparedForExport(bundle)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(bundle.data.expenses[0])
        struct LegacyExpense: Decodable { var amount: Double; var title: String }
        let legacy = try JSONDecoder().decode(LegacyExpense.self, from: data)
        #expect(legacy.amount == 10)
        #expect(legacy.title == "Dinner")
    }

    @Test func csvKeepsTheFullAmountAndSplitColumns() {
        var expense = Expense(title: "Dinner", amount: 30, currency: .usd, date: Date(), category: .food)
        expense.splitMode = .equal
        expense.splitYourShareMinor = 1000
        let bundle = BackupBundle(
            schema: .current(),
            data: BackupBundle.Payload(expenses: [expense], subscriptions: [], customCategories: [], budgets: [], deletedDefaultCategories: []),
            preferences: .empty
        )
        let url = BackupExporter.write(bundle, as: .csv)
        let csv = url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        #expect(csv.contains("Split Mode"))
        #expect(csv.contains("30.00"))
        let parsed = GenericCSVAdapter.parse(csv, fallbackCurrency: .usd)
        #expect(parsed.expenses.first?.amount == 30)
        #expect(parsed.expenses.first?.splitMode == .equal)
        #expect(parsed.expenses.first?.splitYourShareMinor == 1000)
    }
}

struct SplitSimplifyTests {
    @Test func cycleNeedsNoTransfers() {
        let a = UUID(), b = UUID(), c = UUID()
        // A paid for B, B paid for C, C paid for A, equal amounts: nets cancel in a cycle? 
        // Direct nets: A +10, B 0, C -10 is a chain. A cycle of equal debts nets to zero already.
        let nets: [UUID?: Int64] = [a: 0, b: 0, c: 0]
        #expect(SplitSimplify.transfers(nets: nets, names: [:]).isEmpty)
    }

    @Test func chainCollapsesToOnePayment() {
        let a = UUID(), b = UUID()
        let nets: [UUID?: Int64] = [a: -500, b: 500]
        let transfers = SplitSimplify.transfers(nets: nets, names: [a: "Arun", b: "Priya"])
        #expect(transfers.count == 1)
        #expect(transfers[0].amountMinor == 500)
    }

    @Test func eightDebtsCanSimplifyAndStayDeterministic() {
        var nets: [UUID?: Int64] = [nil: 300]
        var names: [UUID?: String] = [nil: "You"]
        let ids = (0..<4).map { _ in UUID() }
        nets[ids[0]] = -100
        nets[ids[1]] = -200
        nets[ids[2]] = 150
        nets[ids[3]] = -150
        for (i, id) in ids.enumerated() { names[id] = "P\(i)" }
        // Fix sum to zero: 300 -100 -200 +150 -150 = 0.
        let first = SplitSimplify.transfers(nets: nets, names: names)
        let second = SplitSimplify.transfers(nets: nets, names: names)
        #expect(first == second)
        #expect(first.count <= 4)
        var applied = nets
        for transfer in first {
            applied[transfer.from, default: 0] += transfer.amountMinor
            applied[transfer.to, default: 0] -= transfer.amountMinor
        }
        #expect(applied.values.allSatisfy { $0 == 0 })
    }

    @Test func greedyPathRunsForLargeGroups() {
        var nets: [UUID?: Int64] = [:]
        var names: [UUID?: String] = [:]
        for i in 0..<14 {
            let id = UUID()
            nets[id] = i < 7 ? -100 : 100
            names[id] = "M\(i)"
        }
        let transfers = SplitSimplify.transfers(nets: nets, names: names)
        #expect(!transfers.isEmpty)
        #expect(transfers.count <= 13)
    }
}

struct SplitUPITests {
    @Test func linkIsEncodedAndEligibilityIsStrict() {
        #expect(SplitUPI.isValidID("priya@okaxis"))
        #expect(!SplitUPI.isValidID("not-an-id"))
        #expect(SplitUPI.isEligible(currencyCode: "INR", upiID: "me@upi", personOwesYou: true, amountMinor: 80000))
        #expect(!SplitUPI.isEligible(currencyCode: "USD", upiID: "me@upi", personOwesYou: true, amountMinor: 80000))
        #expect(!SplitUPI.isEligible(currencyCode: "INR", upiID: "me@upi", personOwesYou: false, amountMinor: 80000))
        let link = SplitUPI.payLink(vpa: "me@upi", name: "Rushi Raj", amountMinor: 160000, note: "Dinner")
        #expect(link?.contains("upi://pay?") == true)
        #expect(link?.contains("am=1600.00") == true)
        #expect(link?.contains("cu=INR") == true)
        #expect(link?.contains("Rushi%20Raj") == true || link?.contains("Rushi Raj") == true)
    }

    @Test func approvedReminderDuplicateAndPillCopy() {
        #expect(SplitStrings.reminderTheyOwe == "Hi {name}, just a reminder: your share for {title} on {date} was {amount}, and it's {balance} all together. Thanks!")
        #expect(SplitStrings.reminderTrip == "Hi {name}, here's where {trip} landed: your balance is {amount}. Easiest way to settle: {payments}. Thanks!")
        #expect(SplitStrings.duplicate("Priya") == "Priya is already in your list. Add another Priya?")
        #expect(SplitStrings.pillOnFriend(name: "Arjun", share: "₹300.00", owe: "₹200.00") == "Paid by Arjun · your share ₹300.00 · you owe ₹200.00")
        #expect(SplitStrings.simplifyDebts == "Fewer payments")
        #expect(SplitStrings.tripSimplifyNote == "Fewer payments. Nobody's balance changes.")
        #expect(SplitStrings.noTripsBody == "Group a trip's expenses and see a short set of payments that settles everyone.")
        #expect(SplitStrings.remindFooter == "CashLens only prepares the text. You choose where it goes, and nothing is sent by the app.")
        #expect(SplitStrings.reminderMessage(name: "Priya", title: "Dinner", date: "2 Jan", amount: "₹800.00", balance: "₹1,400.00") == "Hi Priya, just a reminder: your share for Dinner on 2 Jan was ₹800.00, and it's ₹1,400.00 all together. Thanks!")
        #expect(SplitStrings.tripPays(from: "Neha", to: "You", amount: "₹1,950.00") == "Neha pays you ₹1,950.00")
        #expect(SplitStrings.tripPays(from: "You", to: "Arjun", amount: "₹400.00") == "You pays Arjun ₹400.00")
        #expect(SplitStrings.tripReminder(name: "Neha", trip: "Goa", amount: "₹600.00", payments: "Neha pays you ₹600.00") == "Hi Neha, here's where Goa landed: your balance is ₹600.00. Easiest way to settle: Neha pays you ₹600.00. Thanks!")
        let catalog = Dictionary(uniqueKeysWithValues: SplitStrings.reviewCatalog)
        #expect(catalog["remind.template"] == SplitStrings.reminderTheyOwe)
        #expect(catalog["remind.tripTemplate"] == SplitStrings.reminderTrip)
        #expect(catalog["split.duplicate"] == "{name} is already in your list. Add another {name}?")
        #expect(catalog["split.pill.on.friend"] == "Paid by {name} · your share {amount} · you owe {owed}")
        #expect(catalog["trip.simplifyDebts"] == "Fewer payments")
        #expect(catalog["trip.simplify.note"] == "Fewer payments. Nobody's balance changes.")
        #expect(catalog["trip.empty.body"] == "Group a trip's expenses and see a short set of payments that settles everyone.")
        #expect(catalog["remind.footer"] == SplitStrings.remindFooter)
    }

    @Test func friendPillOwedAmountDropsAfterAPartialSettlement() {
        let arjun = Person(name: "Arjun")
        var cab = Expense(title: "Cab", amount: 900, currency: .inr, date: Date(), category: .transportation)
        cab.splitMode = .equal
        cab.splitPayerPersonID = arjun.id
        cab.splitYourShareMinor = 30000
        let shares = [
            SplitShare(expenseID: cab.id, personID: nil, amountMinor: 30000, sortIndex: 0),
            SplitShare(expenseID: cab.id, personID: arjun.id, amountMinor: 30000, sortIndex: 1),
            SplitShare(expenseID: cab.id, personID: UUID(), amountMinor: 30000, sortIndex: 2)
        ]
        let before = SplitBalances.Snapshot(expenses: [cab], shares: shares, settlements: [], people: [arjun])
        #expect(SplitBalances.remainingOwedToPayer(payerID: arjun.id, yourShareMinor: 30000, expenseAlreadyCounted: true, snapshot: before, digits: 2) == 30000)

        let partial = Settlement(fromPersonID: nil, toPersonID: arjun.id, amountMinor: 10000)
        let after = SplitBalances.Snapshot(expenses: [cab], shares: shares, settlements: [partial], people: [arjun])
        let owed = SplitBalances.remainingOwedToPayer(payerID: arjun.id, yourShareMinor: 30000, expenseAlreadyCounted: true, snapshot: after, digits: 2)
        #expect(owed == 20000)
        #expect(owed != cab.splitYourShareMinor)
        let pill = SplitStrings.pillOnFriend(name: "Arjun", share: "₹300.00", owe: "₹200.00")
        #expect(pill.contains("your share ₹300.00"))
        #expect(pill.contains("you owe ₹200.00"))
    }
}

struct SplitMigrationTests {
    @Test func cashLensThreeWithSplitEntitiesStillOpensATwoStore() throws {
        // Covered in depth by StoreMigrationTests; this asserts the new entities exist after migration.
        let bundles = [Bundle.main] + Bundle.allBundles + Bundle.allFrameworks
        let modelURL = bundles.compactMap { $0.url(forResource: "CashLens", withExtension: "momd") }.first
        let url = try #require(modelURL)
        let v3 = try #require(NSManagedObjectModel(contentsOf: url.appendingPathComponent("CashLens 3.mom")))
        #expect(v3.entitiesByName["PersonEntity"] != nil)
        #expect(v3.entitiesByName["SplitShareEntity"] != nil)
        #expect(v3.entitiesByName["SettlementEntity"] != nil)
        #expect(v3.entitiesByName["SplitGroupEntity"] != nil)
        #expect(v3.entitiesByName["ExpenseEntity"]?.attributesByName["splitMode"]?.isOptional == true)
    }
}

struct SplitTripAccessTests {
    @Test func proCanAlwaysUseTripsAndFreeFollowsTheFlag() {
        #expect(SplitAccess.tripsUnlocked(isPro: true))
        #expect(SplitAccess.canCreateTrip(isPro: true))
        #expect(SplitAccess.tripsUnlocked(isPro: false) == SplitAccess.tripsDefaultToFree)
        #expect(SplitAccess.canCreateTrip(isPro: false) == SplitAccess.tripsDefaultToFree)
    }

    @Test func lapseKeepsAnExpenseOnItsTripAndBlocksANewAssignment() {
        let trip = UUID()
        let other = UUID()
        #expect(SplitAccess.canAssignExpense(to: trip, existingGroupID: trip, isPro: false))
        #expect(SplitAccess.canAssignExpense(to: nil, existingGroupID: trip, isPro: false))
        #expect(SplitAccess.canAssignExpense(to: other, existingGroupID: trip, isPro: true))
        if SplitAccess.tripsDefaultToFree {
            #expect(SplitAccess.canAssignExpense(to: trip, existingGroupID: nil, isPro: false))
        } else {
            #expect(!SplitAccess.canAssignExpense(to: trip, existingGroupID: nil, isPro: false))
            #expect(!SplitAccess.canAssignExpense(to: other, existingGroupID: trip, isPro: false))
        }
    }

    @Test func existingTripStaysInTheStoreWhenProIsOff() throws {
        // Reuse the suite store. A second PersistenceController deadlocks the hosted runner.
        let context = BiweeklySubscriptionTests.persistence.container.viewContext
        let group = SplitGroup(name: "Goa weekend", memberIDs: [])
        let entity = SplitGroupEntity(context: context)
        entity.apply(group)
        try context.save()

        let request = NSFetchRequest<SplitGroupEntity>(entityName: "SplitGroupEntity")
        request.predicate = NSPredicate(format: "id == %@", group.id as CVarArg)
        let stored = try context.fetch(request)
        #expect(stored.count == 1)
        #expect(stored.first?.name == "Goa weekend")
        #expect(!SplitAccess.canCreateTrip(isPro: false) || SplitAccess.tripsDefaultToFree)
        context.delete(entity)
        try context.save()
    }

    @Test func backupRoundTripKeepsTripsWithNoProCheck() throws {
        let group = SplitGroup(name: "Goa weekend")
        var expense = Expense(title: "Dinner", amount: 30, currency: .usd, date: Date(timeIntervalSince1970: 100), category: .food)
        expense.splitMode = .equal
        expense.splitYourShareMinor = 1000
        expense.splitGroupID = group.id
        var payload = BackupBundle.Payload(expenses: [expense], subscriptions: [], customCategories: [], budgets: [], deletedDefaultCategories: [])
        payload.splitGroups = [group]
        let bundle = BackupBundle(schema: .current(), data: payload, preferences: .empty)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(bundle)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(BackupBundle.self, from: data)
        #expect(decoded.data.splitGroups.map(\.name) == ["Goa weekend"])
        #expect(decoded.data.expenses.first?.splitGroupID == group.id)

        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let exporter = try String(contentsOf: root.appendingPathComponent("CashLens/Backup/BackupExporter.swift"), encoding: .utf8)
        let importer = try String(contentsOf: root.appendingPathComponent("CashLens/Backup/BackupImporter.swift"), encoding: .utf8)
        #expect(!exporter.contains("SplitAccess"))
        #expect(!exporter.contains("isPro"))
        #expect(!importer.contains("SplitAccess"))
        #expect(!importer.contains("isPro"))
    }

    @Test func noCodePathDeletesOrHidesTripsForFreeLapsedOrTestFlightUsers() throws {
        #expect(!SplitAccess.tripsDefaultToFree)
        #expect(!SplitAccess.tripsUnlocked(isPro: false))
        #expect(SplitAccess.tripsUnlocked(isPro: true))

        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let folders = ["CashLens", "Shared", "CashLensWidgets"]
        var clearCalls: [String] = []
        var groupDeletes: [String] = []
        for folder in folders {
            let sources = root.appendingPathComponent(folder)
            guard FileManager.default.fileExists(atPath: sources.path) else { continue }
            let enumerator = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)!
            for case let url as URL in enumerator where url.pathExtension == "swift" {
                let text = try String(contentsOf: url, encoding: .utf8)
                if text.contains("clearSplitData()") {
                    clearCalls.append(url.lastPathComponent)
                }
                if text.contains("SplitGroupEntity") && (text.contains("context.delete") || text.contains("NSBatchDeleteRequest")) {
                    groupDeletes.append(url.lastPathComponent)
                }
                // TestFlight and App Store builds share the Release binary.
                // Trip storage must not branch on the receipt or the build channel.
                #expect(!text.contains("sandboxReceipt"), "\(url.lastPathComponent) branches on the receipt")
                #expect(!text.contains("appStoreReceiptURL"), "\(url.lastPathComponent) reads the receipt")
            }
        }
        #expect(Set(clearCalls) == Set(["ExpenseViewModel+Splits.swift", "ExpenseViewModel+Maintenance.swift"]))
        let maintenance = try String(contentsOf: root.appendingPathComponent("CashLens/ViewModels/ExpenseViewModel+Maintenance.swift"), encoding: .utf8)
        #expect(maintenance.contains("func clearAllData()"))
        #expect(maintenance.contains("clearSplitData()"))
        #expect(!maintenance.contains("isPro"))
        #expect(!maintenance.contains("SplitAccess"))
        #expect(Set(groupDeletes) == Set(["ExpenseViewModel+Splits.swift", "BackupImporter.swift"]))

        let splits = try String(contentsOf: root.appendingPathComponent("CashLens/ViewModels/ExpenseViewModel+Splits.swift"), encoding: .utf8)
        #expect(splits.contains("canCreateTrip"))
        #expect(splits.contains("canAssignExpense"))
        #expect(splits.contains("splitGroups = fetchGroups()"))
        let fetchStart = try #require(splits.range(of: "private func fetchGroups()"))
        let fetchBody = String(splits[fetchStart.lowerBound...].prefix(280))
        #expect(fetchBody.contains("NSFetchRequest<SplitGroupEntity>"))
        #expect(!fetchBody.contains("predicate"))
        #expect(!fetchBody.contains("isPro"))
        #expect(!fetchBody.contains("SplitAccess"))

        let home = try String(contentsOf: root.appendingPathComponent("CashLens/Views/SplitsHomeView.swift"), encoding: .utf8)
        #expect(home.contains("TripsSection("))
        #expect(!home.contains("segment == 1 && SplitAccess.tripsUnlocked"))
        let tripsStart = try #require(home.range(of: "struct TripsSection"))
        let afterTrips = home[tripsStart.upperBound...]
        let tripsEnd = afterTrips.range(of: "\nstruct ")?.lowerBound ?? home.endIndex
        let tripsBody = String(home[tripsStart.lowerBound..<tripsEnd])
        #expect(tripsBody.contains("viewModel.splitGroups.filter { !$0.isArchived }"))
        #expect(tripsBody.contains("viewModel.splitGroups.filter(\\.isArchived)"))
        #expect(!tripsBody.contains("isPro"))
        #expect(!tripsBody.contains("SplitAccess"))

        let importer = try String(contentsOf: root.appendingPathComponent("CashLens/Backup/BackupImporter.swift"), encoding: .utf8)
        #expect(importer.contains("wipeStore"))
        #expect(!importer.contains("isPro"))
        #expect(!importer.contains("SplitAccess"))
        let exporter = try String(contentsOf: root.appendingPathComponent("CashLens/Backup/BackupExporter.swift"), encoding: .utf8)
        #expect(exporter.contains("SplitGroupEntity"))
        #expect(!exporter.contains("isPro"))
        #expect(!exporter.contains("SplitAccess"))

        let pro = try String(contentsOf: root.appendingPathComponent("CashLens/Models/ProManager.swift"), encoding: .utf8)
        #expect(pro.contains("CLForcePro"))
        #expect(pro.contains("#if DEBUG"))
        #expect(!pro.contains("SplitGroup"))
        #expect(!pro.contains("clearSplitData"))

        let paywall = try String(contentsOf: root.appendingPathComponent("CashLens/Views/PaywallView.swift"), encoding: .utf8)
        #expect(paywall.contains("Settle group trips in fewer payments"))
        #expect(paywall.contains("Simplified settle-up for trips"))
        #expect(paywall.contains("Add everyone's trip expenses, and CashLens works out a short set of payments that settles the whole group."))
        #expect(paywall.contains("Scan a receipt and CashLens suggests the amount and merchant, all on-device"))
        #expect(paywall.contains("Point your camera at a receipt and CashLens suggests the amount and merchant for you to check. Processed entirely on your device."))
        #expect(paywall.contains("CSV import from Mint, YNAB and bank statements"))
        #expect(paywall.contains("Import CSVs from Mint, YNAB and many bank statements. CashLens matches the columns for you."))
        #expect(!paywall.contains("fewest"))
        let features = try String(contentsOf: root.appendingPathComponent("PRO_FEATURES.md"), encoding: .utf8)
        #expect(features.contains("Basic split bills: people, balances, settle up, and reminders"))
        #expect(features.contains("**Pro:** Trips with simplified settle-up"))
    }

    @Test func contactPickDoesNotDismissTheAddPersonSheet() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sheet = try String(contentsOf: root.appendingPathComponent("CashLens/Views/SplitSheetView.swift"), encoding: .utf8)
        let start = try #require(sheet.range(of: "ContactNamePicker { picked in"))
        let body = String(sheet[start.lowerBound...].prefix(280))
        #expect(body.contains("name = picked"))
        // The picker dismisses itself. A second dismiss closes Add person
        // before the picked name can be saved.
        #expect(!body.contains("showingContacts = false"))
        let picker = try String(contentsOf: root.appendingPathComponent("CashLens/Views/ContactNamePicker.swift"), encoding: .utf8)
        #expect(picker.contains("CNContactFormatter.string(from: contact, style: .fullName)"))
        #expect(!picker.contains("phoneNumbers"))
        #expect(!picker.contains("emailAddresses"))
        #expect(!picker.contains("contact.identifier"))
    }

    @Test func splitAndSettleSheetsStayOnScreenForVoiceOver() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sheet = try String(contentsOf: root.appendingPathComponent("CashLens/Views/SplitSheetView.swift"), encoding: .utf8)
        #expect(sheet.contains(".accessibilityAddTraits(.isModal)"))
        let home = try String(contentsOf: root.appendingPathComponent("CashLens/Views/SplitsHomeView.swift"), encoding: .utf8)
        let settleStart = try #require(home.range(of: "struct SettleUpSheet"))
        let afterSettle = home[settleStart.upperBound...]
        let settleEnd = afterSettle.range(of: "\nstruct ")?.lowerBound ?? home.endIndex
        let settleBody = String(home[settleStart.lowerBound..<settleEnd])
        #expect(settleBody.contains(".accessibilityAddTraits(.isModal)"))
        #expect(settleBody.contains(".accessibilityLabel(SplitStrings.amount)"))
        #expect(settleBody.contains(".accessibilityLabel(SplitStrings.note)"))
        let avatar = try String(contentsOf: root.appendingPathComponent("CashLens/Views/ContactNamePicker.swift"), encoding: .utf8)
        #expect(avatar.contains("accessibilityElementsHidden = true"))
        #expect(avatar.contains("label.isAccessibilityElement = false"))
    }

    @Test func tripShareMovesBelowTheHeaderAtAccessibilitySizes() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let home = try String(contentsOf: root.appendingPathComponent("CashLens/Views/SplitsHomeView.swift"), encoding: .utf8)
        let start = try #require(home.range(of: "struct TripDetailView"))
        let body = String(home[start.lowerBound...])
        #expect(body.contains("dynamicTypeSize.isAccessibilitySize"))
        #expect(body.contains("Text(SplitStrings.tripShare)"))
        let header = try #require(body.range(of: "if dynamicTypeSize.isAccessibilitySize"))
        let stacked = String(body[header.lowerBound...].prefix(280))
        #expect(stacked.contains("SheetHeader(title: group?.name ?? SplitStrings.tripsSegment, onClose: { dismiss() })"))
        #expect(!stacked.contains("Button(SplitStrings.tripShare)"))
        let scroll = try #require(body.range(of: "ScrollView"))
        let scrolled = String(body[scroll.lowerBound...].prefix(900))
        #expect(scrolled.contains("Text(SplitStrings.tripShare)"))
        #expect(scrolled.contains(".fixedSize(horizontal: false, vertical: true)"))
    }
}
