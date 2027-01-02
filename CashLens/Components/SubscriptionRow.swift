import SwiftUI

/// One row in the Subscriptions list.
///
/// Design goals vs. the legacy row:
/// - **One** status line per row (no redundant "Soon" label + colored dot + due
///   date line + inline "PAUSED" badge all competing).
/// - Monthly equivalent is only shown when the billing frequency is *not*
///   monthly (otherwise it repeats the amount).
/// - Mark-as-Paid is a compact inline action, not a full-row button — the row
///   rhythm stays tight whether the sub is due or not.
/// - Long-press context menu provides pause / resume / mark-paid / skip / delete.
///   (No `.swipeActions` — rows live in a `LazyVStack`, not a `List`, so
///   swipe actions silently never render there.)
struct SubscriptionRow: View {
    let subscription: Subscription
    let monthlyEquivalentText: String?
    let onToggle: () -> Void
    let onEdit: () -> Void
    let onMarkPaid: (() -> Void)?
    var onSkip: (() -> Void)? = nil
    let onDelete: (() -> Void)?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // MARK: - Derived

    private var tint: Color {
        Color.forCategory(subscription.category.color)
    }

    /// Canonical status the row communicates. `.paused`, `.overdue`, `.dueToday`,
    /// `.dueSoon`, `.scheduled` — mutually exclusive.
    private enum Status {
        case paused, overdue(Int), dueToday, dueSoon(Int), scheduled
    }

    private var status: Status {
        if !subscription.isActive { return .paused }
        let days = subscription.daysUntilNext
        if days < 0 { return .overdue(abs(days)) }
        if days == 0 { return .dueToday }
        if days <= 3 { return .dueSoon(days) }
        return .scheduled
    }

    private var statusColor: Color {
        switch status {
        case .paused: return .secondary
        case .overdue, .dueToday: return .red
        case .dueSoon: return .orange
        case .scheduled: return .green
        }
    }

    private var statusText: String {
        switch status {
        case .paused:
            return "Paused"
        case .overdue(let d):
            return "Overdue by \(d) day\(d == 1 ? "" : "s")"
        case .dueToday:
            return "Due today"
        case .dueSoon(let d):
            return "Due in \(d) day\(d == 1 ? "" : "s")"
        case .scheduled:
            // Relative phrasing while the renewal is near enough to
            // reason about ("in 9 days" beats mentally diffing dates);
            // past two weeks, the absolute date is the clearer read.
            // Pluralized the same way as the dueSoon/overdue cases,
            // with a "today" form guarding the day-0 edge.
            let days = subscription.daysUntilNext
            if days == 0 {
                return "Renews today"
            }
            if days <= 14 {
                return "Renews in \(days) day\(days == 1 ? "" : "s")"
            }
            return "Renews \(subscription.formattedNextDueDate)"
        }
    }

    /// Card stroke for the attention states. Due today / overdue get a
    /// soft red ring (same "tinted ring over the glass edge" language
    /// as the budget cards' warning states) — enough to catch the eye
    /// scanning the list, nowhere near an alarm banner.
    private var attentionStroke: Color? {
        switch status {
        case .overdue, .dueToday: return statusColor.opacity(0.30)
        default: return nil
        }
    }

    private var showMarkAsPaid: Bool {
        onMarkPaid != nil
            && subscription.isActive
            && subscription.daysUntilNext <= 0
    }

    // MARK: - Body

    var body: some View {
        // Tap-to-edit is a gesture on the card, NOT an enclosing Button:
        // "Mark paid" is a Button *inside* the row, and nested SwiftUI
        // buttons resolve taps unreliably (the outer one can swallow the
        // inner's hit). With `onTapGesture` on the container, the child
        // Button always wins for taps on itself.
        Group {
            // At accessibility sizes the amount and Mark paid refuse
            // to shrink, so a side-by-side row clips the bill name
            // and the custom schedule. Stack them under the title.
            if dynamicTypeSize.isAccessibilitySize {
                accessibilityRow
            } else {
                standardRow
            }
        }
        .padding(Theme.Spacing.lg)
        // `cardSurface()` already paints the elevation (crisp + soft
        // shadow + hairline border). A second `.softShadow()` on top
        // tripled the per-row shadow passes during scroll — the
        // audit caught this as a P0 reason Subscriptions scrolled
        // jittery with many rows. One elevation source per cell.
        .cardSurface(
            stroke: attentionStroke,
            strokeWidth: 1
        )
        .opacity(subscription.isActive ? 1 : 0.72)
        .contentShape(Rectangle())
        // Pointer feedback (iPad trackpad); no-op on touch.
        .hoverEffect(.highlight)
        .onTapGesture {
            HapticManager.shared.lightTap()
            onEdit()
        }
        .contextMenu {
            contextMenuContent
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(subscription.name), \(subscription.formattedAmount), \(subscription.scheduleLabel), \(statusText)")
        .accessibilityHint(showMarkAsPaid
            ? "Tap to edit. Use Mark paid, or long-press for more actions."
            : "Tap to edit. Long-press for more actions. Mark paid appears when this bill is due today or overdue.")
    }

    // MARK: - Pieces

    private var iconBadge: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(subscription.isActive ? 0.22 : 0.12))
                .frame(width: 46, height: 46)

            Image(systemName: subscription.category.icon)
                .font(.system(size: 19, weight: .semibold))
                .foregroundColor(tint.opacity(subscription.isActive ? 1.0 : 0.6))
        }
    }

    private var standardRow: some View {
        HStack(spacing: Theme.Spacing.lg) {
            iconBadge

            VStack(alignment: .leading, spacing: 4) {
                titleLine(lineLimit: 1)
                statusLine(lineLimit: 2)
                monthlyEquivalent(lineLimit: 1)
            }

            Spacer(minLength: Theme.Spacing.sm)

            trailing
        }
    }

    private var accessibilityRow: some View {
        HStack(alignment: .top, spacing: Theme.Spacing.lg) {
            iconBadge

            VStack(alignment: .leading, spacing: 6) {
                titleLine(lineLimit: 3)
                statusLine(lineLimit: 4)
                monthlyEquivalent(lineLimit: 2)
                HStack(alignment: .center, spacing: Theme.Spacing.sm) {
                    amountText
                    Spacer(minLength: Theme.Spacing.sm)
                    trailingAction
                }
            }
        }
    }

    private func titleLine(lineLimit: Int) -> some View {
        Text(subscription.name)
            .font(.system(size: 16, weight: .semibold, design: .rounded))
            .foregroundColor(.primary)
            .lineLimit(lineLimit)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func statusLine(lineLimit: Int) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Circle()
                .fill(statusColor)
                .frame(width: 6, height: 6)
                .padding(.top, 5)

            Text("\(subscription.scheduleLabel) · \(statusText)")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(statusColor)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private func monthlyEquivalent(lineLimit: Int) -> some View {
        if let monthlyEquivalentText, subscription.isActive,
           subscription.frequency != .monthly {
            Text("≈ \(monthlyEquivalentText)")
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(lineLimit)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var trailing: some View {
        VStack(alignment: .trailing, spacing: 6) {
            amountText
            trailingAction
        }
    }

    private var amountText: some View {
        Text(subscription.formattedAmount)
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .foregroundColor(.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    @ViewBuilder
    private var trailingAction: some View {
        if showMarkAsPaid, let onMarkPaid {
            Button {
                HapticManager.shared.mediumTap()
                onMarkPaid()
                HapticManager.shared.success()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10, weight: .bold))
                    Text("Mark paid")
                        .font(.system(size: 12, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Color.appPrimary)
                .clipShape(Capsule())
                .shadow(color: Color.appPrimary.opacity(0.3), radius: 4, x: 0, y: 2)
            }
            .buttonStyle(.plain)
        } else if subscription.reminderEnabled && subscription.isActive {
            Image(systemName: "bell.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(.secondary.opacity(0.6))
        }
    }

    @ViewBuilder
    private var contextMenuContent: some View {
        Button(action: onEdit) {
            Label("Edit", systemImage: "pencil")
        }

        Button(action: onToggle) {
            Label(
                subscription.isActive ? "Pause" : "Resume",
                systemImage: subscription.isActive ? "pause.circle" : "play.circle"
            )
        }

        if subscription.isActive && subscription.daysUntilNext <= 0, let onMarkPaid {
            Button(action: onMarkPaid) {
                Label("Mark as Paid", systemImage: "checkmark.circle")
            }
        }

        if subscription.isActive && subscription.daysUntilNext <= 0, let onSkip {
            Button(action: onSkip) {
                Label("Skip This Payment", systemImage: "forward.end")
            }
        }

        if let onDelete {
            Button(role: .destructive, action: {
                HapticManager.shared.mediumTap()
                onDelete()
            }) {
                Label("Delete", systemImage: "trash")
            }
        }
    }
}

#Preview {
    VStack(spacing: 12) {
        SubscriptionRow(
            subscription: Subscription.sampleData[0],
            monthlyEquivalentText: nil,
            onToggle: {},
            onEdit: {},
            onMarkPaid: {},
            onDelete: {}
        )

        SubscriptionRow(
            subscription: {
                var s = Subscription.sampleData[1]
                s.isActive = false
                return s
            }(),
            monthlyEquivalentText: nil,
            onToggle: {},
            onEdit: {},
            onMarkPaid: nil,
            onDelete: {}
        )

        SubscriptionRow(
            subscription: {
                var s = Subscription.sampleData[2]
                s.nextDueDate = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
                return s
            }(),
            monthlyEquivalentText: nil,
            onToggle: {},
            onEdit: {},
            onMarkPaid: {},
            onDelete: {}
        )
    }
    .padding(24)
    .background(Color(.systemGroupedBackground))
}
