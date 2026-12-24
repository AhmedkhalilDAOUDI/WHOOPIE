import SwiftUI

// MARK: - Chart entrance
//
// Lines wipe in from the left and bars grow from their baseline one after another, once, when the chart
// first appears. Timings and the bar pattern are adapted from evilcharts (MIT, see ATTRIBUTION.md).
//
// The mask moves, never the plotted values: a mark animated up from 0 would briefly state a reading that
// was never recorded, and Swift Charts replays such an animation whenever the body re-evaluates (#104).

public enum ChartRevealMath {
    static let lineDuration: Double = 1
    static let barDuration: Double = 0.5
    /// Delay between neighbouring bars, before `maxStagger` applies.
    static let barStagger: Double = 0.05
    /// Longest the last bar may wait, so 90 days take no longer to arrive than 7.
    static let maxStagger: Double = 0.3

    static func spread(bars: Int) -> Double { min(maxStagger, barStagger * Double(max(0, bars - 1))) }

    /// Seconds from the first bar starting to the last one landing.
    public static func duration(bars: Int) -> Double { spread(bars: bars) + barDuration }

    /// Share of its full height the bar at `position` (0 = first, 1 = last) shows at `time`, eased out.
    public static func growth(position: Double, bars: Int, time: Double) -> Double {
        let t = min(1, max(0, (time - position * spread(bars: bars)) / barDuration))
        return 1 - pow(1 - t, 3)
    }
}

/// Uncovers the plot as `time` runs from 0 to `end`. At the end it covers more than the plot, so nothing
/// drawn just outside the bounds stays cut off.
private struct ChartRevealShape: Shape {
    var time: Double
    let end: Double
    /// Number of bars, or nil for a left-to-right wipe.
    let bars: Int?
    /// Bars sit in equal slots across the plot. Otherwise the growth is sampled finely along the width.
    let slotted: Bool

    var animatableData: Double {
        get { time }
        set { time = newValue }
    }

    func path(in rect: CGRect) -> Path {
        guard time < end else { return Path(rect.insetBy(dx: -200, dy: -200)) }
        guard let bars else {
            return Path(CGRect(x: rect.minX, y: rect.minY - 200, width: rect.width * time / end, height: rect.height + 400))
        }
        let columns = slotted ? max(1, bars) : 64
        let width = rect.width / CGFloat(columns)
        var path = Path()
        for column in 0..<columns {
            let position = columns > 1 ? Double(column) / Double(columns - 1) : 0
            let height = rect.height * ChartRevealMath.growth(position: position, bars: bars, time: time)
            path.addRect(CGRect(x: rect.minX + CGFloat(column) * width, y: rect.maxY - height, width: width, height: height))
        }
        return path
    }
}

private struct ChartReveal: ViewModifier {
    let bars: Int?
    let slotted: Bool
    /// Starts finished, so a view rendered off screen (the PDF report, a widget) is never blank.
    @State private var time = Double.infinity
    @State private var played = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared

    func body(content: Content) -> some View {
        let end = bars.map(ChartRevealMath.duration) ?? ChartRevealMath.lineDuration
        content
            .mask { ChartRevealShape(time: min(time, end), end: end, bars: bars, slotted: slotted) }
            .onAppear {
                guard !played else { return }
                played = true
                guard !motion.poseStill(reduceMotion) else { return }
                time = 0
                // The next turn of the run loop: both writes in this one would cancel out.
                DispatchQueue.main.async {
                    withAnimation(bars == nil ? .timingCurve(0, 0.7, 0.5, 1, duration: end) : .linear(duration: end)) {
                        time = end
                    }
                }
            }
    }
}

public extension View {
    /// Plays the chart entrance on the plot area once. Use inside `chartPlotStyle`, so the axes stay put.
    /// iPhone only; elsewhere the plot is returned unchanged.
    @ViewBuilder func chartReveal(bars: Int? = nil, slotted: Bool = false) -> some View {
        #if os(iOS)
        modifier(ChartReveal(bars: bars, slotted: slotted))
        #else
        self
        #endif
    }
}

/// Grid line strokes. iPhone reads values off dashed horizontal lines and drops the vertical ones (after
/// evilcharts); nil keeps the system stroke everywhere else.
public enum ChartGrid {
    #if os(iOS)
    public static let value: StrokeStyle? = StrokeStyle(lineWidth: 1, dash: [3, 3])
    public static let time: StrokeStyle? = StrokeStyle(lineWidth: 0)
    public static let valueColor = NoopVisualStyle.divider
    #else
    public static let value: StrokeStyle? = nil
    public static let time: StrokeStyle? = nil
    public static let valueColor = StrandPalette.hairline.opacity(0.4)
    #endif
}

public extension ChartGrid {
    /// Where an area fill starts. On iPhone that is the visible floor of a fitted axis, so the gradient fades
    /// out inside the plot instead of far below it; an axis that includes 0 still fills to 0.
    static func areaFloor(_ domain: ClosedRange<Double>) -> Double {
        #if os(iOS)
        domain.contains(0) ? 0 : domain.lowerBound
        #else
        0
        #endif
    }
}

#if !os(watchOS)
// MARK: - Touch readout

public extension View {
    /// Touch-and-hold, then drag, to read a chart that otherwise answers only to a pointer. The hold is what
    /// leaves scrolling alone. `onMove` gets the finger's x, then nil when it lifts. iPhone only.
    @ViewBuilder func chartTouchScrub(enabled: Bool = true, onMove: @escaping (CGFloat?) -> Void) -> some View {
        #if os(iOS)
        modifier(ChartTouchScrub(enabled: enabled, onMove: onMove))
        #else
        self
        #endif
    }
}

#if os(iOS)
private struct ChartTouchScrub: ViewModifier {
    let enabled: Bool
    let onMove: (CGFloat?) -> Void
    @State private var engaged = false

    func body(content: Content) -> some View {
        content.gesture(
            LongPressGesture(minimumDuration: 0.25, maximumDistance: 8)
                .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .local))
                .onChanged { value in
                    guard case .second(true, let drag) = value else { return }
                    if !engaged {
                        engaged = true
                        StrandHaptic.selection.play()
                    }
                    if let drag { move(drag.location.x) }
                }
                .onEnded { _ in
                    engaged = false
                    move(nil)
                },
            including: enabled ? .all : .subviews)
    }

    // Non-animating, or Swift Charts replays the line's own animation (#104).
    private func move(_ x: CGFloat?) {
        var tx = Transaction()
        tx.disablesAnimations = true
        withTransaction(tx) { onMove(x) }
    }
}
#endif
#endif
