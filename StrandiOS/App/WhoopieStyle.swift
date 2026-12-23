#if os(iOS)
import SwiftUI
import StrandDesign

/// Shared appearance across tab stacks and presented screens.
struct WhoopieBackground: View {
    @AppStorage("whoopie.burgundy") private var burgundy = false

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
    @AppStorage("whoopie.burgundy") private var burgundy = false

    var body: some View {
        Picker("Appearance", selection: $burgundy) {
            Text("Black").tag(false)
            Text("Burgundy").tag(true)
        }
        .pickerStyle(.segmented)
    }
}

/// The first four LivingOrb profiles are reserved for Healthspan.
enum WhoopieMetric: Int {
    case sleep = 4, recovery, strain

    var color: Color {
        switch self {
        case .sleep: Color(red: 0.73, green: 0.69, blue: 1)
        case .recovery: Color(red: 0.45, green: 0.93, blue: 0.76)
        case .strain: Color(red: 1, green: 0.47, blue: 0.58)
        }
    }
}

struct WhoopieParticleView: View {
    let metric: WhoopieMetric
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @ObservedObject private var motion = NoopMotionState.shared
    @State private var visible = false

    var body: some View {
        LivingOrbView(level: metric.rawValue, playing: visible && phase == .active && !motion.poseStill(reduceMotion))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .mask {
                GeometryReader { proxy in
                    let radius = min(proxy.size.width, proxy.size.height) / 2
                    RadialGradient(colors: [.white, .clear], center: .center,
                                   startRadius: radius * 0.82, endRadius: radius)
                }
            }
            .onAppear { visible = true }
            .onDisappear { visible = false }
    }
}

struct WhoopieScoreOrb: View {
    let metric: WhoopieMetric
    let value: Double?
    let size: CGFloat

    private var reading: String {
        guard let value, value.isFinite else { return "—" }
        if metric == .strain { return value.formatted(.number.precision(.fractionLength(1))) }
        return (value / 100).formatted(.percent.precision(.fractionLength(0)))
    }

    var body: some View {
        ZStack {
            WhoopieParticleView(metric: metric)
            Text(reading)
                .font(.system(size: size * 0.21, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(width: size * 0.62)
                .foregroundStyle(.white)
                .shadow(color: .black, radius: 2)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
    }
}
#endif
