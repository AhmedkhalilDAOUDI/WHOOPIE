import SwiftUI

// MARK: - Border beam
//
// A light that travels round a card's edge while something is running: a reply being written, a strap
// syncing. Written for this app after Border Beam from libraries.dev (MIT, see
// ATTRIBUTION.md), with its rotating window and its fades, in the palette's own colours.

private struct BorderBeam: ViewModifier {
    let active: Bool
    let cornerRadius: CGFloat
    let tint: Color
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared

    func body(content: Content) -> some View {
        content
            .overlay {
                if active {
                    if motion.poseStill(reduceMotion) {
                        edge.strokeBorder(tint.opacity(0.6), lineWidth: 1.5)
                    } else {
                        // 30 fps is smooth at this speed and halves the work of an effect that may run for a whole sync.
                        TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                            beam(turn: timeline.date.timeIntervalSinceReferenceDate / 2.4)
                        }
                        .transition(.opacity)
                    }
                }
            }
            .animation(.easeInOut(duration: active ? 0.6 : 0.5), value: active)
    }

    private var edge: RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius, style: .continuous) }

    private func beam(turn: Double) -> some View {
        let light = AngularGradient(
            stops: [.init(color: .clear, location: 0), .init(color: tint.opacity(0.5), location: 0.18),
                    .init(color: tint, location: 0.27), .init(color: StrandPalette.textPrimary, location: 0.3),
                    .init(color: .clear, location: 0.34), .init(color: .clear, location: 1)],
            center: .center, angle: .degrees(turn.truncatingRemainder(dividingBy: 1) * 360))
        return ZStack {
            edge.strokeBorder(light, lineWidth: 5).opacity(0.22)
            edge.strokeBorder(light, lineWidth: 1.5)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

public extension View {
    /// Runs a light round the edge while `active`. Quiet motion shows a steady edge instead. iPhone only.
    @ViewBuilder func borderBeam(active: Bool, cornerRadius: CGFloat = NoopMetrics.cardRadius,
                                 tint: Color = StrandPalette.accent) -> some View {
        #if os(iOS)
        modifier(BorderBeam(active: active, cornerRadius: cornerRadius, tint: tint))
        #else
        self
        #endif
    }
}
