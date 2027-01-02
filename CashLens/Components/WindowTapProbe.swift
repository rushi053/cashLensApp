import SwiftUI
import UIKit

/// Reports each touch in screen coordinates without consuming it.
///
/// On iPad, the touch that dismisses a floating decimal pad is delivered
/// to the keyboard window, not the app window, so the view underneath
/// never sees it. Watching every window keeps that point so the form
/// can move focus to the field the user actually touched.
struct WindowTapProbe: UIViewRepresentable {
    /// `fromAppWindow` is false when the touch was delivered to the
    /// keyboard window. On iPad that is the tap that dismisses the
    /// floating decimal pad, and the control underneath never sees it.
    var onTap: (_ point: CGPoint, _ fromAppWindow: Bool) -> Void

    func makeUIView(context: Context) -> ProbeView {
        let view = ProbeView()
        view.onTap = onTap
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.onTap = onTap
    }

    static func dismantleUIView(_ uiView: ProbeView, coordinator: ()) {
        uiView.uninstall()
    }

    final class ProbeView: UIView {
        var onTap: ((CGPoint, Bool) -> Void)?
        private var recognizers: [TouchDownRecorder] = []
        private var watchedWindows: [UIWindow] = []

        override func didMoveToWindow() {
            super.didMoveToWindow()
            installIfNeeded()
        }

        override func willMove(toWindow newWindow: UIWindow?) {
            if newWindow == nil {
                uninstall()
            }
            super.willMove(toWindow: newWindow)
        }

        func installIfNeeded() {
            guard window != nil, recognizers.isEmpty else { return }
            watchVisibleWindows()
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(windowBecameVisible(_:)),
                name: UIWindow.didBecomeVisibleNotification,
                object: nil
            )
        }

        @objc private func windowBecameVisible(_ notification: Notification) {
            guard let candidate = notification.object as? UIWindow else { return }
            watch(candidate)
        }

        private func watchVisibleWindows() {
            let windows = UIApplication.shared.connectedScenes
                .compactMap { $0 as? UIWindowScene }
                .flatMap(\.windows)
            for candidate in windows {
                watch(candidate)
            }
        }

        private func watch(_ candidate: UIWindow) {
            guard !watchedWindows.contains(where: { $0 === candidate }) else { return }
            let recorder = TouchDownRecorder()
            recorder.cancelsTouchesInView = false
            recorder.delaysTouchesBegan = false
            recorder.delaysTouchesEnded = false
            recorder.onPoint = { [weak self] point, window in
                guard let self else { return }
                self.onTap?(point, window === self.window)
            }
            candidate.addGestureRecognizer(recorder)
            recognizers.append(recorder)
            watchedWindows.append(candidate)
        }

        func uninstall() {
            NotificationCenter.default.removeObserver(self)
            for (window, recorder) in zip(watchedWindows, recognizers) {
                window.removeGestureRecognizer(recorder)
            }
            watchedWindows.removeAll()
            recognizers.removeAll()
        }
    }

    /// Observes touch-down and then fails, so the touch still reaches
    /// the view that was tapped when the system does deliver it.
    final class TouchDownRecorder: UIGestureRecognizer, UIGestureRecognizerDelegate {
        var onPoint: ((CGPoint, UIWindow) -> Void)?

        override init(target: Any?, action: Selector?) {
            super.init(target: target, action: action)
            delegate = self
        }

        convenience init() {
            self.init(target: nil, action: nil)
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            if let touch = touches.first, let window = touch.window {
                onPoint?(window.convert(touch.location(in: window), to: nil), window)
            }
            state = .failed
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }
}
