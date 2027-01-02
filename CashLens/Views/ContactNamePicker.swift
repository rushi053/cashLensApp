import ContactsUI
import SwiftUI
import UIKit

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

struct PersonAvatar: UIViewRepresentable {
    let name: String
    var colorIndex: Int = 0
    var size: CGFloat = 36

    /// Existing category tints, so avatars follow the same palette as the rest of the app.
    static let paletteNames = [
        "food", "transportation", "entertainment", "shopping",
        "utilities", "health", "education", "travel"
    ]

    func makeUIView(context: Context) -> PersonAvatarView {
        let view = PersonAvatarView()
        view.isAccessibilityElement = false
        view.accessibilityElementsHidden = true
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: PersonAvatarView, context: Context) {
        uiView.configure(name: name, colorIndex: colorIndex, size: size)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: PersonAvatarView, context: Context) -> CGSize? {
        CGSize(width: size, height: size)
    }

    static func initials(_ name: String) -> String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first }.map(String.init)
        return letters.joined().uppercased()
    }
}

/// Draws the initials in UIKit so VoiceOver does not speak the decorative letter.
final class PersonAvatarView: UIView {
    private let label = UILabel()
    private var side: CGFloat = 36

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        label.textAlignment = .center
        label.isAccessibilityElement = false
        label.font = UIFont.preferredFont(forTextStyle: .caption1).withWeight(.semibold)
        addSubview(label)
    }

    required init?(coder: NSCoder) { nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        label.frame = bounds
        layer.cornerRadius = bounds.width / 2
    }

    override var accessibilityElements: [Any]? {
        get { [] }
        set { }
    }

    func configure(name: String, colorIndex: Int, size: CGFloat) {
        let palette = PersonAvatar.paletteNames
        let tint = UIColor(Color.forCategory(palette[abs(colorIndex) % palette.count]))
        label.text = PersonAvatar.initials(name)
        label.textColor = tint
        backgroundColor = tint.withAlphaComponent(0.16)
        side = size
        invalidateIntrinsicContentSize()
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: side, height: side)
    }
}

private extension UIFont {
    func withWeight(_ weight: UIFont.Weight) -> UIFont {
        let descriptor = fontDescriptor.addingAttributes([
            .traits: [UIFontDescriptor.TraitKey.weight: weight]
        ])
        return UIFont(descriptor: descriptor, size: pointSize)
    }
}
