import Foundation

/// Refund links are display-only. Totals keep using each refund's
/// `signedAmount`, so linking never changes a sum.
enum RefundLinking {
    /// Net shown on the original expense: the purchase minus refunds
    /// linked to it, not below zero. Unlinked refunds are ignored.
    static func displayedNet(of original: Expense, in expenses: [Expense]) -> Double {
        let refunded = linkedRefundTotal(for: original.id, in: expenses)
        return max(0, original.amount - refunded)
    }

    static func linkedRefundTotal(for originalID: UUID, in expenses: [Expense]) -> Double {
        expenses
            .filter { $0.isRefund && $0.refundOfExpenseID == originalID }
            .reduce(0) { $0 + $1.amount }
    }

    static func linkedRefunds(for originalID: UUID, in expenses: [Expense]) -> [Expense] {
        expenses
            .filter { $0.isRefund && $0.refundOfExpenseID == originalID }
            .sorted { $0.date > $1.date }
    }

    /// Purchases a refund can point at, newest first. Same calendar day
    /// counts, even when the purchase was logged later that day.
    static func candidates(forRefundOn date: Date, excluding refundID: UUID?, in expenses: [Expense], calendar: Calendar = .current) -> [Expense] {
        let refundDay = calendar.startOfDay(for: date)
        return expenses
            .filter { expense in
                !expense.isRefund
                    && expense.id != refundID
                    && calendar.startOfDay(for: expense.date) <= refundDay
            }
            .sorted { $0.date > $1.date }
    }

    /// A link whose original is missing, or that points at another refund,
    /// is stored as no link.
    static func sanitized(_ expenses: [Expense]) -> [Expense] {
        let originals = Set(expenses.filter { !$0.isRefund }.map(\.id))
        return expenses.map { expense in
            var copy = expense
            if let link = copy.refundOfExpenseID, !copy.isRefund || !originals.contains(link) {
                copy.refundOfExpenseID = nil
            }
            return copy
        }
    }

    /// Month total used to prove linking does not change the books.
    static func netTotal(of expenses: [Expense]) -> Double {
        expenses.reduce(0) { $0 + $1.signedAmount }
    }
}
