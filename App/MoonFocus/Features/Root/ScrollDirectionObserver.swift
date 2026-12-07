import SwiftUI
import UIKit

/// Reports which way the user is dragging any vertically scrollable content, so the tab bar can step aside.
/// One recognizer on the window covers every `ScrollView` and `List` on iOS 17 and later, and it never takes
/// touches away from the content.
struct ScrollDirectionObserver: UIViewRepresentable {
    /// `true` when the content is being scrolled further down, `false` when it is being scrolled back up.
    let onScroll: (Bool) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onScroll: onScroll) }

    func makeUIView(context: Context) -> AttachingView {
        let view = AttachingView()
        view.isUserInteractionEnabled = false
        view.recognizer = context.coordinator.recognizer
        return view
    }

    func updateUIView(_ view: AttachingView, context: Context) { context.coordinator.onScroll = onScroll }

    static func dismantleUIView(_ view: AttachingView, coordinator: Coordinator) {
        coordinator.recognizer.view?.removeGestureRecognizer(coordinator.recognizer)
    }

    /// Moves the recognizer onto whichever window hosts this (invisible) view.
    final class AttachingView: UIView {
        var recognizer: UIPanGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let recognizer else { return }
            recognizer.view?.removeGestureRecognizer(recognizer)
            window?.addGestureRecognizer(recognizer)
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        /// Finger travel needed before the bar reacts, so small jitters do not toggle it.
        private static let threshold: CGFloat = 24

        var onScroll: (Bool) -> Void
        let recognizer = UIPanGestureRecognizer()
        private var isOverScrollableContent = false
        private var anchor: CGFloat = 0

        init(onScroll: @escaping (Bool) -> Void) {
            self.onScroll = onScroll
            super.init()
            recognizer.addTarget(self, action: #selector(panned))
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
        }

        /// Looked up by position: SwiftUI does not report a view inside the scroll view as the touched one.
        /// Horizontal shelves are not tall enough to count, so the vertical scroll view around them is found.
        private static func hasVerticalScrollView(at point: CGPoint, in view: UIView, window: UIWindow) -> Bool {
            guard !view.isHidden, view.alpha > 0.01 else { return false }
            if let scroll = view as? UIScrollView, scroll.contentSize.height > scroll.bounds.height + 1,
               scroll.bounds.contains(scroll.convert(point, from: window)) {
                return true
            }
            return view.subviews.contains { hasVerticalScrollView(at: point, in: $0, window: window) }
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc private func panned() {
            // A sheet on top scrolls its own content; the bar underneath must not react to it.
            guard let window = recognizer.view as? UIWindow, window.rootViewController?.presentedViewController == nil else { return }
            if recognizer.state == .began {
                anchor = 0
                isOverScrollableContent = Self.hasVerticalScrollView(at: recognizer.location(in: window), in: window, window: window)
            }
            guard isOverScrollableContent else { return }
            guard recognizer.state == .changed else { return }
            let translation = recognizer.translation(in: recognizer.view)
            guard abs(translation.y) > abs(translation.x) else { return }
            let travelled = translation.y - anchor
            guard abs(travelled) > Self.threshold else { return }
            anchor = translation.y
            onScroll(travelled < 0)
        }
    }
}
