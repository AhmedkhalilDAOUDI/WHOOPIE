#if os(iOS)
import SwiftUI
import StrandDesign

/// Shared appearance across tab stacks and presented screens.
struct WhoopieBackground: View {
    @AppStorage(NoopVisualStyle.burgundyKey) private var burgundy = false

    var body: some View {
        LinearGradient(colors: burgundy ? [
            Color(red: 0.42, green: 0.075, blue: 0.18),
            Color(red: 0.21, green: 0.045, blue: 0.105),
            Color(red: 0.085, green: 0.04, blue: 0.06),
            Color(red: 0.05, green: 0.04, blue: 0.045)
        ] : [.black, .black], startPoint: .topLeading, endPoint: .bottom)
        .ignoresSafeArea()
    }
}

struct WhoopieThemePicker: View {
    @AppStorage(NoopVisualStyle.burgundyKey) private var burgundy = false

    var body: some View {
        SegmentedPillControl([false, true], selection: $burgundy, fillsAvailableWidth: true) {
            $0 ? String(localized: "Burgundy") : String(localized: "Black")
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Appearance")
    }
}

enum WhoopieTheme {
    /// Fill for primary actions and the current selection. White text on it measures about 9:1.
    static let action = NoopVisualStyle.action
    static let gutter: CGFloat = 18
}

extension View {
    func whoopieCard() -> some View {
        padding(NoopMetrics.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { NoopPanelSurface() }
    }
}

/// Dims on touch without moving the surrounding layout.
struct WhoopiePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.pressFeedback(configuration.isPressed, scale: 1, dim: 0.55)
    }
}

/// The shell's primary button: full width, one per screen.
struct WhoopieActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background { NoopActionFill(Capsule(), fill: WhoopieTheme.action) }
            .contentShape(Capsule())
            .pressFeedback(configuration.isPressed, dim: 0.9)
    }
}

/// Holds a chart's place while its data loads. A fast load never shows it, so nothing flashes.
struct WhoopieSkeleton: View {
    let height: CGFloat
    @State private var shown = false
    @State private var dim = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(NoopVisualStyle.inset)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .opacity(shown ? (dim ? 0.45 : 1) : 0)
            .task {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                withAnimation(StrandMotion.fade) { shown = true }
                guard !motion.poseStill(reduceMotion) else { return }
                withAnimation(.easeInOut(duration: 1).repeatForever(autoreverses: true)) { dim = true }
            }
            .accessibilityRepresentation { ProgressView() }
    }
}

extension View {
    /// Digits roll from the old reading to the new one. Quiet motion swaps them in place.
    func rollingNumber(_ value: Double?) -> some View { modifier(RollingNumber(value: value)) }
}

private struct RollingNumber: ViewModifier {
    let value: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared

    func body(content: Content) -> some View {
        content
            .contentTransition(motion.poseStill(reduceMotion) ? .identity : .numericText(value: value ?? 0))
            .animation(.spring(response: 0.6, dampingFraction: 0.85), value: value)
    }
}

/// Rows drawn as one card. Every row owns a bottom rule; the last one is clipped away.
struct WhoopieGroup<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.bottom, -1)
            .clipShape(RoundedRectangle(cornerRadius: NoopMetrics.cardRadius, style: .continuous))
            .background { NoopPanelSurface() }
            .buttonStyle(WhoopiePressStyle())
    }
}

/// The label used by every navigation row in the new shell.
struct WhoopieRow: View {
    let title: Text
    let symbol: String
    var tint: Color?
    var detail = ""
    var value = ""
    /// Replaces the symbol on a row about one of the three scores.
    var orb: ScoreOrbKind?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
        HStack(spacing: 14) {
            if let orb {
                ScoreOrbImage(orb).frame(width: 28, height: 28)
            } else {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(tint ?? StrandPalette.textSecondary)
                    .frame(width: 28)
                    .accessibilityHidden(true)
            }
            layout {
                VStack(alignment: .leading, spacing: 2) {
                    title.foregroundStyle(StrandPalette.textPrimary)
                    if !detail.isEmpty {
                        Text(detail).font(.footnote).foregroundStyle(StrandPalette.textSecondary)
                    }
                }
                if !stacked { Spacer(minLength: 0) }
                if !value.isEmpty {
                    Text(value).monospacedDigit().foregroundStyle(StrandPalette.textPrimary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, NoopMetrics.cardPadding)
        .padding(.vertical, 8)
        .frame(minHeight: detail.isEmpty ? 52 : 62)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            Rectangle().fill(NoopVisualStyle.divider).frame(height: 1).padding(.leading, 58)
        }
    }
}

/// The first four LivingOrb profiles are reserved for Healthspan.
enum WhoopieMetric: Int {
    case sleep = 4, recovery, strain

    var color: Color {
        switch self {
        case .sleep: NoopVisualStyle.sleep
        case .recovery: NoopVisualStyle.recovery
        case .strain: NoopVisualStyle.strain
        }
    }

    var orb: ScoreOrbKind {
        switch self {
        case .sleep: return .sleep
        case .recovery: return .recovery
        case .strain: return .strain
        }
    }

    init(_ kind: ScoreOrbKind) {
        switch kind {
        case .sleep: self = .sleep
        case .recovery: self = .recovery
        case .strain: self = .strain
        }
    }
}

struct WhoopieParticleView: View {
    let metric: WhoopieMetric
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var motion = NoopMotionState.shared
    @State private var visible = false
    @State private var ready = false

    var body: some View {
        LivingOrbView(level: metric.rawValue, playing: visible && phase == .active && !motion.poseStill(reduceMotion),
                      onReady: { ready = $0 })
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .mask {
                GeometryReader { proxy in
                    let radius = min(proxy.size.width, proxy.size.height) / 2
                    RadialGradient(colors: [.white, .clear], center: .center,
                                   startRadius: radius * 0.82, endRadius: radius)
                }
            }
            .background {
                // The still frame stands in while the web canvas loads, so an orb is never dark.
                ScoreOrbImage(metric.orb, behindNumber: true)
                    .scaleEffect(1 / 1.24)
                    .opacity(ready ? 0 : 1)
                    .animation(.easeOut(duration: 0.3), value: ready)
            }
            .onAppear { visible = true }
            .onDisappear { visible = false }
    }
}

/// The orb is always lit; a missing score reads as a dash inside it.
struct WhoopieScoreOrb: View {
    let metric: WhoopieMetric
    let value: Double?
    let size: CGFloat

    private var score: Double? { value.flatMap { $0.isFinite ? $0 : nil } }

    private var reading: String {
        guard let score else { return "—" }
        if metric == .strain { return score.formatted(.number.precision(.fractionLength(1))) }
        return (score / 100).formatted(.percent.precision(.fractionLength(0)))
    }

    var body: some View {
        ZStack {
            RadialGradient(colors: [metric.color.opacity(0.22), .clear], center: .center,
                           startRadius: 0, endRadius: size * 0.44)
                .accessibilityHidden(true)
            WhoopieParticleView(metric: metric)
            Text(reading)
                .font(.system(size: size * 0.2, weight: .bold))
                .monospacedDigit()
                .rollingNumber(score)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(width: size * 0.62)
                .foregroundStyle(score == nil ? StrandPalette.textSecondary : .white)
                .shadow(color: .black, radius: 3)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
    }
}
#endif
