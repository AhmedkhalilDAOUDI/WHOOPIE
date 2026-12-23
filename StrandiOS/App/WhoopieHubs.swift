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
    @AppStorage("whoopie.burgundy") private var burgundy = false
    @EnvironmentObject private var repo: Repository
    @Environment(\.scrollToTopSignal) private var scrollToTop

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(title)
                        .font(.system(.largeTitle, design: burgundy ? .serif : .default, weight: .semibold))
                        .accessibilityAddTraits(.isHeader)
                        .id("top")
                    content()
                }
                .padding(20)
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
    let value: String

    init(_ title: LocalizedStringKey, _ symbol: String, _ route: Route, value: String = "") {
        self.title = title
        self.symbol = symbol
        self.route = route
        self.value = value
    }

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 24).foregroundStyle(.secondary)
                Text(title)
                Spacer()
                Text(value).monospacedDigit()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
            .frame(minHeight: 52)
            .overlay(alignment: .bottom) { Divider() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct HubPlot: View {
    let points: [TrendPoint]
    let tint: Color
    var bars = false

    var body: some View {
        Chart(points) { point in
            if bars {
                BarMark(x: .value("Day", point.date, unit: .day), y: .value("Minutes", point.value))
                    .cornerRadius(4)
            } else {
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value))
                    .symbol(.circle)
                    .symbolSize(points.count > 40 ? 0 : 16)
            }
        }
        .foregroundStyle(tint)
        .frame(height: 145)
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

private func hubDuration(_ minutes: Double) -> String {
    Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
}

struct WhoopieTrain: View {
    @EnvironmentObject private var repo: Repository
    @State private var latest: WorkoutRow?
    @State private var trace: [TrendPoint] = []
    @State private var loaded = false
    @State private var showingWorkout = false

    var body: some View {
        HubPage(title: "Train") {
            if let row = latest {
                Button { showingWorkout = true } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(WorkoutSource.displaySport(row.sport)).font(.headline)
                        Text(hubDuration((row.durationS ?? Double(row.endTs - row.startTs)) / 60))
                            .font(.system(.largeTitle, weight: .semibold)).monospacedDigit()
                        Text(Date(timeIntervalSince1970: Double(row.startTs)), format: .dateTime.month().day().hour().minute())
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(.plain)
                if !trace.isEmpty {
                    Text("Heart rate · bpm").font(.headline)
                    HubPlot(points: trace, tint: WhoopieMetric.strain.color)
                }
                if let hr = row.avgHr {
                    Text("Average heart rate  \(hr) bpm").foregroundStyle(.secondary)
                }
                Button("Workout details") { showingWorkout = true }
            } else if loaded {
                Text("No workouts in the last 90 days.").foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
            NavigationLink(value: HubRoute.live) {
                Label("Live workout", systemImage: "waveform.path.ecg")
                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 14)
                    .background(Color(red: 0.51, green: 0.11, blue: 0.24), in: Capsule())
                    .foregroundStyle(.white)
            }
            VStack(spacing: 0) {
                HubLink("Workout history", "figure.run", TabRoute.workouts)
                HubLink("Strength training", "dumbbell", HubRoute.lifts)
                HubLink("Intervals", "timer", HubRoute.timer)
                HubLink("Strain", "bolt", TabRoute.metric(HeroRingMetric.effort))
            }
        }
        .sheet(isPresented: $showingWorkout) {
            if let latest { NavigationStack { WorkoutDetailView(row: latest) } }
        }
        .task(id: repo.refreshSeq) {
            let row = await repo.workoutRows(days: 90).first
            var points: [TrendPoint] = []
            if let row {
                let buckets = await repo.workoutHrBuckets(from: row.startTs, to: row.endTs, source: row.source)
                points = buckets.map { TrendPoint(date: Date(timeIntervalSince1970: Double($0.ts)), value: $0.bpm) }
            }
            guard !Task.isCancelled else { return }
            latest = row
            trace = points
            loaded = true
        }
    }
}

struct WhoopieTrends: View {
    @EnvironmentObject private var repo: Repository

    private var week: [DailyMetric] {
        let now = Date()
        let first = Repository.localDayKey(Calendar.current.date(byAdding: .day, value: -6, to: now) ?? now)
        let last = Repository.localDayKey(now)
        return repo.days.filter { $0.day >= first && $0.day <= last }.sorted { $0.day < $1.day }
    }

    private func average(_ values: [Double]) -> Double? {
        values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    var body: some View {
        let days = week
        let sleep = days.compactMap(\.totalSleepMin)
        let recovery = average(days.compactMap(\.recovery))
        let strain = average(days.compactMap(\.strain).map { UnitFormatter.effortValue($0, scale: .whoop) })
        HubPage(title: "Trends") {
            Text("Last 7 days").font(.headline)
            if let mean = average(sleep) {
                Text(hubDuration(mean)).font(.system(.largeTitle, weight: .semibold))
                Text("Average sleep · \(sleep.count) nights recorded").foregroundStyle(.secondary)
                HubPlot(points: days.compactMap { day in
                    guard let value = day.totalSleepMin, let date = hubDayParser.date(from: day.day)
                    else { return nil }
                    return TrendPoint(date: date, value: value)
                }, tint: WhoopieMetric.sleep.color, bars: true)
            } else {
                Text("No sleep data for the last 7 days.").foregroundStyle(.secondary)
            }
            VStack(spacing: 0) {
                HubLink("Sleep", "moon", TabRoute.sleep, value: average(sleep).map(hubDuration) ?? "—")
                HubLink("Recovery", "heart", TabRoute.metric(HeroRingMetric.charge), value: recovery.map { "\(Int($0.rounded()))%" } ?? "—")
                HubLink("Strain", "bolt", TabRoute.metric(HeroRingMetric.effort), value: strain?.formatted(.number.precision(.fractionLength(1))) ?? "—")
            }
            VStack(spacing: 0) {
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
                AgeOrb(diameter: 262, vitality: vitality) {
                    VStack {
                        Text(ages.last?.value.formatted(.number.precision(.fractionLength(1))) ?? "—")
                            .font(.system(size: 50, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text("WHOOPIE AGE").font(.caption.bold()).tracking(1.4)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            if loaded {
                Text("Age history").font(.headline)
                Picker("Age history", selection: $months) {
                    Text("1M").tag(1)
                    Text("3M").tag(3)
                    Text("6M").tag(6)
                    Text("1Y").tag(12)
                }
                .pickerStyle(.segmented)
                if history.isEmpty {
                    Text("No age estimates in this period.").foregroundStyle(.secondary)
                } else {
                    if let first = history.first, let last = history.last, last.date > first.date {
                        HStack {
                            Text(first.value, format: .number.precision(.fractionLength(1)))
                            Image(systemName: "arrow.right")
                            Text(last.value, format: .number.precision(.fractionLength(1)))
                            Text("years")
                        }
                        .font(.headline)
                        .monospacedDigit()
                    }
                    HubPlot(points: history, tint: WhoopieMetric.recovery.color)
                }
            } else {
                ProgressView()
            }
            WhoopieStressPreview()
            VStack(spacing: 0) {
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
