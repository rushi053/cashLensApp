import SwiftUI

/// Text that wraps only at spaces.
///
/// SwiftUI hyphenates a long word when the line is narrow, so
/// "Subscriptions" became "Subscrip- / tions" at accessibility sizes.
/// Word joiners keep each word intact. If a single word still cannot
/// fit, `minimumScaleFactor` on the caller shrinks it instead of
/// breaking it.
struct WordSafeText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(Self.keepingWordsWhole(text))
            .accessibilityLabel(text)
    }

    static func keepingWordsWhole(_ text: String) -> String {
        text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == " " })
            .map { word in word.map(String.init).joined(separator: "\u{2060}") }
            .joined(separator: " ")
    }
}
