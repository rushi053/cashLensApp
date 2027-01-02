import SwiftUI

/// Picks the purchase a refund belongs to. Newest earlier expenses
/// first, searchable by title.
struct RefundLinkPicker: View {
    let expenses: [Expense]
    let refundDate: Date
    let refundID: UUID?
    @Binding var selection: UUID?
    let formattedAmount: (Double) -> String

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var rows: [Expense] {
        let candidates = RefundLinking.candidates(forRefundOn: refundDate, excluding: refundID, in: expenses)
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return candidates }
        return candidates.filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
    }

    var body: some View {
        NavigationStack {
            List {
                Button("None") {
                    selection = nil
                    dismiss()
                }
                ForEach(rows) { expense in
                    Button {
                        selection = expense.id
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(expense.title)
                                .foregroundColor(.primary)
                                .lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack {
                                Text(expense.date.formatted(date: .abbreviated, time: .omitted))
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text(formattedAmount(expense.amount))
                                    .foregroundColor(.primary)
                                    .monospacedDigit()
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .accessibilityLabel("\(expense.title), \(formattedAmount(expense.amount))")
                }
            }
            .searchable(text: $query, prompt: "Search expenses")
            .safeAreaPadding(.bottom, 8)
            .navigationTitle("Refund for")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}
