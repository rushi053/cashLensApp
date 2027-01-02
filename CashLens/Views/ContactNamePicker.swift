import ContactsUI
import SwiftUI

/// Out-of-process contact picker. Reads only the formatted name.
/// No Contacts permission prompt.
struct ContactNamePicker: UIViewControllerRepresentable {
    var onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.displayedPropertyKeys = [CNContactGivenNameKey, CNContactFamilyNameKey]
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: CNContactPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let parent: ContactNamePicker
        init(parent: ContactNamePicker) { self.parent = parent }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            let name = CNContactFormatter.string(from: contact, style: .fullName)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !name.isEmpty { parent.onPick(name) }
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) {}
    }
}

struct PersonAvatar: View {
    let name: String
    var colorIndex: Int = 0
    var size: CGFloat = 36

    /// Existing category tints, so avatars follow the same palette as the rest of the app.
    private static let paletteNames = [
        "food", "transportation", "entertainment", "shopping",
        "utilities", "health", "education", "travel"
    ]

    var body: some View {
        let tint = Color.forCategory(Self.paletteNames[abs(colorIndex) % Self.paletteNames.count])
        Text(Self.initials(name))
            .font(Theme.Typography.caption.weight(.semibold))
            .foregroundColor(tint)
            .frame(width: size, height: size)
            .background(Circle().fill(tint.opacity(0.16)))
            .accessibilityHidden(true)
    }

    static func initials(_ name: String) -> String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first }.map(String.init)
        return letters.joined().uppercased()
    }
}
