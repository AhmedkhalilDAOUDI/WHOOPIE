import SwiftUI
#if os(iOS)
import UIKit
#endif

/// The sideways swipe that changes the day on classic and Liquid Today, and the tab on the iPhone's tab roots.
enum HorizontalSwipe {
    /// Clearly horizontal and far enough to be deliberate.
    static func accepts(dx: CGFloat, dy: CGFloat) -> Bool {
        abs(dx) > abs(dy) * 1.5 && abs(dx) > 50
    }
}

extension View {
    /// Calls `onSwipe` with the horizontal travel. `unless` gets where the finger landed (this view's own
    /// coordinates) and how long it rested before moving; returning true leaves that drag to the content,
    /// so the heart rate charts keep theirs.
    func horizontalSwipe(unless excluded: @escaping (CGPoint, TimeInterval) -> Bool = { _, _ in false },
                         onSwipe: @escaping (CGFloat) -> Void) -> some View {
        #if os(iOS)
        background(HorizontalPan(excluded: excluded, onSwipe: onSwipe))
        #else
        simultaneousGesture(DragGesture(minimumDistance: 24).onEnded { value in
            let dx = value.translation.width
            guard !excluded(value.startLocation, 0),
                  HorizontalSwipe.accepts(dx: dx, dy: value.translation.height) else { return }
            onSwipe(dx)
        })
        #endif
    }
}

#if os(iOS)
/// A UIKit pan because a SwiftUI `DragGesture` cannot do both halves: attached simultaneously it lets the
/// button under the finger fire as well, so swiping across "Start session" started one, and attached
/// exclusively it blocks vertical scrolling. This one only begins sideways, and beginning cancels the press.
///
/// Attached to the WINDOW and filtered to this screen, like `TapOutsideFields`.
private struct HorizontalPan: UIViewRepresentable {
    let excluded: (CGPoint, TimeInterval) -> Bool
    let onSwipe: (CGFloat) -> Void

    func makeUIView(context: Context) -> Probe { Probe() }

    func updateUIView(_ probe: Probe, context: Context) {
        probe.excluded = excluded
        probe.onSwipe = onSwipe
    }

    static func dismantleUIView(_ probe: Probe, coordinator: ()) { probe.detach() }

    /// A chart that is read by holding claims the touch at once, which stopped a quick swipe across it from
    /// ever starting. Until that hold is reached, only scrolling may stop the pan there.
    final class Pan: UIPanGestureRecognizer {
        var awaitingHold: () -> Bool = { false }

        override func canBePrevented(by other: UIGestureRecognizer) -> Bool {
            (other is UIPanGestureRecognizer || !awaitingHold()) && super.canBePrevented(by: other)
        }
    }

    final class Probe: UIView, UIGestureRecognizerDelegate {
        var excluded: (CGPoint, TimeInterval) -> Bool = { _, _ in false }
        var onSwipe: (CGFloat) -> Void = { _ in }
        private var recognizer: UIPanGestureRecognizer?
        private var start = CGPoint.zero
        private var startTime: TimeInterval = 0
        private var heldFor: TimeInterval { ProcessInfo.processInfo.systemUptime - startTime }

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            guard let window else { return }
            let pan = Pan(target: self, action: #selector(panned))
            // Excluded once held, but not yet: the touch is on such a chart.
            pan.awaitingHold = { [weak self] in
                guard let self else { return false }
                return excluded(start, .infinity) && !excluded(start, heldFor)
            }
            pan.maximumNumberOfTouches = 1
            pan.delegate = self
            window.addGestureRecognizer(pan)
            recognizer = pan
        }

        func detach() {
            if let recognizer { recognizer.view?.removeGestureRecognizer(recognizer) }
            recognizer = nil
        }

        deinit { detach() }

        @objc private func panned(_ pan: UIPanGestureRecognizer) {
            guard pan.state == .ended else { return }
            // From where the finger landed: `translation` only counts from the moment the pan took over.
            let end = pan.location(in: self)
            let dx = end.x - start.x
            if HorizontalSwipe.accepts(dx: dx, dy: end.y - start.y) { onSwipe(dx) }
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let touched = touch.view, let view = screen?.view, touched.isDescendant(of: view) else { return false }
            start = touch.location(in: self)
            startTime = touch.timestamp
            // With a page to go back to, the left edge stays the system's.
            let pushed = (screen?.navigationController?.viewControllers.count ?? 1) > 1
            return !pushed || start.x > 24
        }

        /// From iOS 26 a swipe anywhere on a pushed screen goes back. Without an order the two race, and a
        /// swipe meant for us sometimes closed the screen instead.
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            guard #available(iOS 26.0, *) else { return false }
            return other === screen?.navigationController?.interactiveContentPopGestureRecognizer
        }

        private var screen: UIViewController? {
            sequence(first: self as UIResponder, next: { $0.next })
                .first { $0 is UIViewController } as? UIViewController
        }

        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let pan = gestureRecognizer as? UIPanGestureRecognizer, pan === recognizer else { return true }
            let velocity = pan.velocity(in: self)
            return abs(velocity.x) > abs(velocity.y) * 1.5
                && !excluded(start, heldFor)
        }
    }
}
#endif
