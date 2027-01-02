import SwiftUI

/// Canonical filter / selection chip.
///
/// Unifies the various chip variants currently scattered across Home, All Expenses,
/// Statistics, and Subscriptions. Two shapes:
/// - `.capsule` — filter chips, time frame selectors.
/// - `.rounded` — selection pickers, picker segments.
struct PillChip: View {
    let title: String
    var icon: String? = nil
    let isSelected: Bool
    var shape: Shape = .capsule
    var fullWidth: Bool = false
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    enum Shape {
        case capsule
        case rounded
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.xs + 2) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: Theme.Icon.chip, weight: .medium))
                }
                Text(title)
                    .font(.subheadline)
                    .fontWeight(isSelected ? .semibold : .medium)
                    // At accessibility sizes a chip can be as wide as
                    // the phone. Keep the full name on one line and
                    // scale it down rather than truncating or
                    // hyphenating "Transportation".
                    .lineLimit(1)
                    .minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.45 : 1)
            }
            .padding(.horizontal, Theme.Spacing.lg - 2)
            .padding(.vertical, Theme.Spacing.sm + 2)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .foregroundColor(isSelected ? .white : .primary)
            .background(background)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var background: some View {
        switch shape {
        case .capsule:
            if isSelected {
                Capsule().fill(Color.appPrimary)
            } else {
                Capsule().fill(Color.chipFill)
            }
        case .rounded:
            if isSelected {
                RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                    .fill(Color.appPrimary)
            } else {
                RoundedRectangle(cornerRadius: Theme.Radius.chip, style: .continuous)
                    .fill(Color.chipFill)
            }
        }
    }
}

/// Chip row that stays on one scrolling line at ordinary text sizes,
/// and wraps onto more lines at accessibility sizes so a label is
/// never cut off at the edge of the phone.
struct ChipWrap<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder var content: Content

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            ChipFlowLayout(spacing: Theme.Spacing.sm, rowSpacing: Theme.Spacing.sm) {
                content
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Theme.Spacing.sm) {
                    content
                }
            }
        }
    }
}

// MARK: - Preview

#Preview {
    VStack(spacing: 16) {
        HStack {
            PillChip(title: "All", isSelected: true) {}
            PillChip(title: "Week", isSelected: false) {}
            PillChip(title: "Month", icon: "calendar", isSelected: false) {}
        }

        HStack {
            PillChip(title: "Weekly", icon: "calendar.badge.clock", isSelected: true, shape: .rounded, fullWidth: true) {}
            PillChip(title: "Monthly", icon: "calendar", isSelected: false, shape: .rounded, fullWidth: true) {}
        }
        .padding(.horizontal)
    }
    .padding()
}
