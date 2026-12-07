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
        private weak var scrollView: UIScrollView?
        private var anchor: CGFloat = 0

        init(onScroll: @escaping (Bool) -> Void) {
            self.onScroll = onScroll
            super.init()
            recognizer.addTarget(self, action: #selector(panned))
            recognizer.cancelsTouchesInView = false
            recognizer.delaysTouchesEnded = false
            recognizer.delegate = self
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            // Horizontal shelves are skipped: the search continues to the vertical scroll view around them.
            var view = touch.view
            while let current = view {
                if let scroll = current as? UIScrollView, scroll.contentSize.height > scroll.bounds.height + 1 {
                    scrollView = scroll
                    return true
                }
                view = current.superview
            }
            scrollView = nil
            return false
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        @objc private func panned() {
            // A sheet on top scrolls its own content; the bar underneath must not react to it.
            guard scrollView != nil, recognizer.view.flatMap({ $0 as? UIWindow })?.rootViewController?.presentedViewController == nil else { return }
            if recognizer.state == .began { anchor = 0 }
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
