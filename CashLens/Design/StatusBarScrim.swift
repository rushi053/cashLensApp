import SwiftUI
import UIKit

/// Height of the opaque status-bar cover.
///
/// The overlay reader often reports a zero top inset, because the
/// overlay is already laid out inside the safe area. A 20pt floor
/// then covered a short status bar and left Dynamic Island phones
/// with amounts and titles sitting under the clock. The window inset
/// is the real status-bar height, so the band uses whichever value
/// is larger.
enum StatusBarScrimLayout {
    static func opaqueHeight(readerTop: CGFloat, windowTop: CGFloat) -> CGFloat {
        let top = max(readerTop, windowTop)
        guard top > 0 else { return 0 }
        return top + 6
    }

    static var windowTopInset: CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap(\.windows)
        let window = windows.first(where: \.isKeyWindow) ?? windows.first
        return window?.safeAreaInsets.top ?? 0
    }
}

/// Soft fade under the status bar for scroll views that have no
/// navigation bar of their own (the Today / Insights / You tab roots
/// draw custom headers inside the scroll content).
///
/// Without a bar there is nothing for the system scroll-edge effect
/// to attach to, so scrolled content ran straight under the clock and
/// battery glyphs. This paints an opaque band through the status bar
/// and a short fade below it. The band is invisible while the page
/// sits at its natural top and only shows once content scrolls up.
///
/// Applied at every width: the iPhone Duo inner display is regular
/// width but puts the system tab bar on the trailing edge, so its top
/// edge is as bare as an iPhone's. On iPad the floating top tab bar
/// has its own edge effect; the gradient fades into the same
/// background there and does not read as a second bar.
private struct StatusBarScrim: ViewModifier {
    var enabled: Bool
    var background: Color

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if enabled {
                GeometryReader { proxy in
                    let solid = StatusBarScrimLayout.opaqueHeight(
                        readerTop: proxy.safeAreaInsets.top,
                        windowTop: StatusBarScrimLayout.windowTopInset
                    )
                    if solid > 0 {
                        let fade: CGFloat = 22
                        LinearGradient(
                            stops: [
                                .init(color: background, location: 0),
                                .init(color: background, location: solid / (solid + fade)),
                                .init(color: background.opacity(0), location: 1)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: solid + fade)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                }
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

extension View {
    /// See `StatusBarScrim`.
    func statusBarScrim(enabled: Bool = true, background: Color = .systemBackground) -> some View {
        modifier(StatusBarScrim(enabled: enabled, background: background))
    }
}
