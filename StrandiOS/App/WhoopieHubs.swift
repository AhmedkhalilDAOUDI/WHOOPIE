#if os(iOS)
import SwiftUI
import Charts
import StrandDesign
import WhoopStore

/// Destinations unique to the new tab roots. Value links keep tab reselection and back gestures intact.
private enum HubRoute: Hashable {
    case live, lifts, timer, journal, trends, compare, breathe, alarm, devices

    @ViewBuilder var screen: some View {
        switch self {
        case .live: LiveView()
        case .lifts: LiftLogView()
        case .timer: IntervalTimerView()
        case .journal: WhoopieJournal()
        case .trends: TrendsView()
        case .compare: CompareView()
        case .breathe: BreathingView()
        case .alarm: SmartAlarmView()
        case .devices: DevicesView()
        }
    }
}

private struct HubPage<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: () -> Content
    @EnvironmentObject private var repo: Repository
    @Environment(\.scrollToTopSignal) private var scrollToTop

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(title)
                        .whoopieDisplay(.largeTitle)
                        .accessibilityAddTraits(.isHeader)
                        .id("top")
                    content()
                }
                .padding(.horizontal, WhoopieTheme.gutter)
                .padding(.vertical, 20)
                .frame(maxWidth: 670, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: scrollToTop) { _, _ in reader.scrollTo("top", anchor: .top) }
            .refreshable { await repo.refresh() }
        }
        .navigationDestination(for: HubRoute.self) { $0.screen }
    }
}

private struct HubLink<Route: Hashable>: View {
    let title: LocalizedStringKey
    let symbol: String
    let route: Route
    let orb: ScoreOrbKind?

    init(_ title: LocalizedStringKey, _ symbol: String, _ route: Route, orb: ScoreOrbKind? = nil) {
        self.title = title
        self.symbol = symbol
        self.route = route
        self.orb = orb
    }

    var body: some View {
        NavigationLink(value: route) { WhoopieRow(title: Text(title), symbol: symbol, orb: orb) }
    }
}

private struct HubHeading: View {
    let title: LocalizedStringKey
    var orb: ScoreOrbKind?

    var body: some View {
        HStack(spacing: 8) {
            if let orb { ScoreOrbImage(orb).frame(width: 34, height: 34) }
            Text(title).foregroundStyle(StrandPalette.textPrimary)
            Spacer(minLength: 0)
        }
        .font(.headline)
    }
}

/// Continuous readings on an axis fitted to their own range, so a small change stays visible.
private struct HubLine: View {
    let points: [TrendPoint]
    let tint: Color

    private var domain: ClosedRange<Double> {
        let values = points.map(\.value)
        let low = values.min() ?? 0, high = values.max() ?? 1
        let pad = max((high - low) * 0.2, 1)
        return (low - pad)...(high + pad)
    }

    var body: some View {
        Chart {
            ForEach(points) { point in
                // From the fitted floor, not 0, which is far below this axis.
                AreaMark(x: .value("Date", point.date), yStart: .value("Floor", domain.lowerBound),
                         yEnd: .value("Value", point.value))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.32), tint.opacity(0)],
                                                    startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let last = points.last {
                PointMark(x: .value("Date", last.date), y: .value("Value", last.value))
                    .symbolSize(260).foregroundStyle(tint.opacity(0.25))
                PointMark(x: .value("Date", last.date), y: .value("Value", last.value)).symbolSize(64)
            }
        }
        .foregroundStyle(tint)
        .chartPlotStyle { $0.chartReveal() }
        .chartYScale(domain: domain)
        .chartXScale(range: .plotDimension(endPadding: 12))
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [3, 3])).foregroundStyle(NoopVisualStyle.divider)
                AxisValueLabel().foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisValueLabel().foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .frame(height: 150)
    }
}

/// Seven fixed day slots. A day without a reading stays empty instead of collapsing the axis.
private struct HubWeek: View {
    let points: [TrendPoint]
    let days: [Date]
    let ticks: [Double]
    let tint: Color
    /// Today's total can still grow, so its bar is hatched instead of solid.
    let todayIsOpen: Bool

    private func fill(_ point: TrendPoint) -> AnyShapeStyle {
        guard point.date == days.last else {
            return AnyShapeStyle(LinearGradient(colors: [tint.opacity(0.75), tint.opacity(0.25)], startPoint: .top, endPoint: .bottom))
        }
        if todayIsOpen { return AnyShapeStyle(ImagePaint(image: Self.hatch(tint))) }
        return AnyShapeStyle(LinearGradient(colors: [tint, tint.opacity(0.6)], startPoint: .top, endPoint: .bottom))
    }

    /// One repeat of evilcharts' diagonal hatch: a stripe over the same colour at 30%.
    private static func hatch(_ tint: Color) -> Image {
        let side: CGFloat = 7
        return Image(size: CGSize(width: side, height: side)) { context in
            context.fill(Path(CGRect(x: 0, y: 0, width: side, height: side)), with: .color(tint.opacity(0.3)))
            for shift in [-side, 0, side] {
                var line = Path()
                line.move(to: CGPoint(x: shift - 1, y: side + 1))
                line.addLine(to: CGPoint(x: shift + side + 1, y: -1))
                context.stroke(line, with: .color(tint), lineWidth: 2)
            }
        }
    }

    var body: some View {
        Chart(points) { point in
            BarMark(x: .value("Day", point.date, unit: .day), y: .value("Value", point.value), width: .fixed(20))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5))
                .foregroundStyle(fill(point))
        }
        .chartPlotStyle { $0.chartReveal(bars: days.count, slotted: true) }
        .chartXScale(domain: (days.first ?? .now)...(days.last ?? .now).addingTimeInterval(86_400))
        .chartYScale(domain: 0...(ticks.last ?? 1))
        .chartYAxis {
            AxisMarks(position: .trailing, values: ticks) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [3, 3])).foregroundStyle(NoopVisualStyle.divider)
                AxisValueLabel().foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .chartXAxis {
            // Marks at midday: a centred label needs a following mark, so today's would go missing.
            AxisMarks(values: days.map { $0.addingTimeInterval(43_200) }) { _ in
                AxisValueLabel(format: .dateTime.weekday(.narrow), anchor: .top)
                    .foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .frame(height: 96)
    }
}

// Repository day keys are local calendar dates. Parsing as UTC moves labels back a day west of Greenwich.
private let hubDayParser: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.calendar = Calendar(identifier: .gregorian)
    formatter.timeZone = .autoupdatingCurrent
    formatter.dateFormat = "yyyy-MM-dd"
    return formatter
}()

func hubDay(_ key: String) -> Date? { hubDayParser.date(from: key) }

func hubDuration(_ minutes: Double) -> String {
    Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
}

struct WhoopieTrain: View {
    @EnvironmentObject private var repo: Repository
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var recent: [WorkoutRow] = []
    @State private var trace: [TrendPoint] = []
    @State private var loaded = false
    @State private var showing: WorkoutRow?

    private func minutes(_ row: WorkoutRow) -> Double {
        (row.durationS ?? Double(row.endTs - row.startTs)) / 60
    }

    private func started(_ row: WorkoutRow) -> String {
        Date(timeIntervalSince1970: Double(row.startTs))
            .formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().hour().minute())
    }

    private func stat(_ title: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
                .foregroundStyle(StrandPalette.textPrimary)
            Text(title).font(.footnote).foregroundStyle(StrandPalette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func latest(_ row: WorkoutRow) -> some View {
        Button { showing = row } label: {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    WorkoutTypeIcon(workoutType: row.sport, size: 24, color: WhoopieMetric.strain.color)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(WorkoutSource.displaySport(row.sport)).whoopieDisplay(.title2)
                        Text(started(row)).font(.subheadline).foregroundStyle(StrandPalette.textSecondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    stat("Duration", hubDuration(minutes(row)))
                    if let hr = row.avgHr { stat("Avg HR", "\(hr)") }
                    if let hr = row.maxHr { stat("Max HR", "\(hr)") }
                    if let strain = row.strain {
                        stat("Strain", UnitFormatter.effortValue(strain, scale: .whoop)
                            .formatted(.number.precision(.fractionLength(1))))
                    }
                }
                if trace.count > 1 { HubLine(points: trace, tint: WhoopieMetric.strain.color) }
            }
            .whoopieCard()
        }
        .buttonStyle(WhoopiePressStyle())
        .accessibilityHint("Workout details")
    }

    var body: some View {
        HubPage(title: "Train") {
            if let row = recent.first {
                latest(row)
            } else if loaded {
                Text("No workouts in the last 90 days.")
                    .foregroundStyle(StrandPalette.textSecondary).whoopieCard()
            } else {
                WhoopieSkeleton(height: 160)
            }
            NavigationLink(value: HubRoute.live) {
                Label("Live workout", systemImage: "waveform.path.ecg")
            }
            .buttonStyle(WhoopieActionStyle())
            if recent.count > 1 {
                HubHeading(title: "Recent workouts")
                WhoopieGroup {
                    ForEach(recent.dropFirst().indices, id: \.self) { index in
                        let row = recent[index]
                        Button { showing = row } label: {
                            WhoopieRow(title: Text(WorkoutSource.displaySport(row.sport)),
                                       symbol: WorkoutTypeIconography.systemSymbolName(for: row.sport),
                                       tint: WhoopieMetric.strain.color,
                                       detail: started(row), value: hubDuration(minutes(row)))
                        }
                    }
                }
            }
            WhoopieGroup {
                HubLink("Workout history", "clock.arrow.circlepath", TabRoute.workouts)
                HubLink("Strength training", "dumbbell", HubRoute.lifts)
                HubLink("Intervals", "timer", HubRoute.timer)
                HubLink("Strain", "bolt", TabRoute.metric(HeroRingMetric.effort), orb: .strain)
            }
        }
        .sheet(isPresented: Binding(get: { showing != nil }, set: { if !$0 { showing = nil } })) {
            if let showing { NavigationStack { WorkoutDetailView(row: showing) } }
        }
        .task(id: repo.refreshSeq) {
            let rows = Array(await repo.workoutRows(days: 90).prefix(4))
            var points: [TrendPoint] = []
            if let row = rows.first {
                let buckets = await repo.workoutHrBuckets(from: row.startTs, to: row.endTs, source: row.source)
                points = buckets.map { TrendPoint(date: Date(timeIntervalSince1970: Double($0.ts)), value: $0.bpm) }
            }
            guard !Task.isCancelled else { return }
            recent = rows
            trace = points
            loaded = true
        }
    }
}

struct WhoopieTrends: View {
    @EnvironmentObject private var repo: Repository

    private func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private func panel(_ title: LocalizedStringKey, _ orb: ScoreOrbKind, _ route: TabRoute,
                       _ points: [TrendPoint], _ days: [Date], _ ticks: [Double],
                       _ format: (Double) -> String) -> some View {
        let metric = WhoopieMetric(orb)
        return NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    HubHeading(title: title, orb: orb)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                if let mean = average(points.map(\.value)) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(format(mean)).whoopieDisplay(.title).monospacedDigit().rollingNumber(mean)
                            .foregroundStyle(StrandPalette.textPrimary)
                        Text("Average").font(.subheadline).foregroundStyle(StrandPalette.textSecondary)
                    }
                    HubWeek(points: points, days: days, ticks: ticks, tint: metric.color, todayIsOpen: metric == .strain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Last 7 days")
                        .accessibilityValue(points.map {
                            "\($0.date.formatted(.dateTime.weekday(.wide))) \(format($0.value))"
                        }.joined(separator: ", "))
                } else if repo.loaded {
                    Text("No data").foregroundStyle(StrandPalette.textSecondary)
                } else {
                    WhoopieSkeleton(height: 120)
                }
            }
            .whoopieCard()
        }
        .buttonStyle(WhoopiePressStyle())
    }

    var body: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Repository.logicalDay(Date()))
        let days = (0..<7).reversed().compactMap { calendar.date(byAdding: .day, value: -$0, to: today) }
        let rows = repo.days.compactMap { row in hubDay(row.day).map { (date: $0, row: row) } }
            .filter { days.contains($0.date) }.sorted { $0.date < $1.date }
        let sleep = rows.compactMap { day in day.row.totalSleepMin.map { TrendPoint(date: day.date, value: $0 / 60) } }
        let recovery = rows.compactMap { day in day.row.recovery.map { TrendPoint(date: day.date, value: $0) } }
        let strain = rows.compactMap { day in
            day.row.strain.map { TrendPoint(date: day.date, value: UnitFormatter.effortValue($0, scale: .whoop)) }
        }
        HubPage(title: "Trends") {
            Text("Last 7 days").font(.subheadline).foregroundStyle(StrandPalette.textSecondary)
                .padding(.top, -14)
            let hours = max(10, ((sleep.map(\.value).max() ?? 0) / 2).rounded(.up) * 2)
            panel("Sleep", .sleep, .sleep, sleep, days, [0, hours / 2, hours]) { hubDuration($0 * 60) }
            panel("Recovery", .recovery, .metric(HeroRingMetric.charge), recovery, days, [0, 50, 100]) {
                ($0 / 100).formatted(.percent.precision(.fractionLength(0)))
            }
            panel("Strain", .strain, .metric(HeroRingMetric.effort), strain, days, [0, 7, 14, 21]) {
                $0.formatted(.number.precision(.fractionLength(1)))
            }
            WhoopieGroup {
                HubLink("History & reports", "chart.xyaxis.line", HubRoute.trends)
                HubLink("Compare metrics", "chart.bar.xaxis", HubRoute.compare)
                HubLink("Journal", "book", HubRoute.journal)
            }
        }
    }
}

struct WhoopieHealth: View {
    @EnvironmentObject private var repo: Repository
    @State private var ages: [TrendPoint] = []
    @State private var vitality: Double?
    @State private var months = 1
    @State private var showAge = false
    @State private var loaded = false

    private var history: [TrendPoint] {
        let today = Calendar.current.startOfDay(for: Date())
        let floor = Calendar.current.date(byAdding: .month, value: -months, to: today) ?? today
        return ages.filter { $0.date >= floor }
    }

    var body: some View {
        HubPage(title: "Healthspan") {
            Button { showAge = true } label: {
                AgeOrb(diameter: 300, vitality: vitality) {
                    VStack(spacing: 2) {
                        Text(ages.last?.value.formatted(.number.precision(.fractionLength(1))) ?? "—")
                            .font(.system(size: 60, weight: .semibold)).monospacedDigit()
                        Text("VITÆ Age").font(.subheadline.weight(.medium))
                    }
                    .shadow(color: .black, radius: 4)
                    .accessibilityElement(children: .combine)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, -18)
            }
            .buttonStyle(WhoopiePressStyle())
            VStack(alignment: .leading, spacing: 14) {
                HubHeading(title: "Age history")
                SegmentedPillControl([1, 3, 6, 12], selection: $months, fillsAvailableWidth: true) {
                    switch $0 {
                    case 1: String(localized: "1M")
                    case 3: String(localized: "3M")
                    case 6: String(localized: "6M")
                    default: String(localized: "1Y")
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Age history")
                if !loaded {
                    WhoopieSkeleton(height: 150)
                } else if history.isEmpty {
                    Text("No age estimates in this period.").foregroundStyle(StrandPalette.textSecondary)
                } else {
                    if let first = history.first, let last = history.last, last.date > first.date {
                        HStack(spacing: 8) {
                            Text(first.value, format: .number.precision(.fractionLength(1)))
                                .foregroundStyle(StrandPalette.textSecondary)
                            Image(systemName: "arrow.right").font(.subheadline)
                                .foregroundStyle(StrandPalette.textSecondary)
                            Text(last.value, format: .number.precision(.fractionLength(1)))
                            Text("years")
                        }
                        .whoopieDisplay(.title3)
                        .monospacedDigit()
                        .accessibilityElement(children: .combine)
                    }
                    HubLine(points: history, tint: WhoopieMetric.recovery.color)
                }
            }
            .whoopieCard()
            WhoopieStressPreview()
            WhoopieGroup {
                HubLink("Vitals & Fitness Age", "heart.text.square", TabRoute.health)
                HubLink("Journal", "book", HubRoute.journal)
                HubLink("Breathe", "wind", HubRoute.breathe)
                HubLink("Alarms", "alarm", HubRoute.alarm)
                HubLink("Devices", "applewatch", HubRoute.devices)
            }
        }
        .sheet(isPresented: $showAge) { HealthspanSheet() }
        .task(id: repo.refreshSeq) {
            let values = await repo.exploreSeries(key: "body_age", source: "my-whoop")
            let score = await repo.exploreSeries(key: "vitality", source: "my-whoop").last?.value
            guard !Task.isCancelled else { return }
            ages = values.compactMap { reading in
                guard let date = hubDayParser.date(from: reading.day) else { return nil }
                return TrendPoint(date: date, value: reading.value)
            }
            vitality = score
            loaded = true
        }
    }
}
#endif
