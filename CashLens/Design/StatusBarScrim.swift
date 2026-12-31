import SwiftUI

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
                // The overlay is laid out inside the safe area, so a
                // short fixed height never reached the clock. Read the
                // real top inset from a reader that ignores the safe
                // area, then paint an opaque band through the status
                // bar and a short fade below it.
                GeometryReader { proxy in
                    let top = max(proxy.safeAreaInsets.top, 20)
                    // Stay opaque a few points past the status bar so
                    // amounts and titles cannot sit under the clock,
                    // then fade out over the content below.
                    let solid = top + 6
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
