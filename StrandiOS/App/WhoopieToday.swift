#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandDesign
import WhoopStore
import WhoopProtocol

/// Daily overview. The three orbs use the same stored readings and live effort
/// calculation as Liquid Today, with the 21-point display scale for Strain.
struct WhoopieToday: View {
    private enum DashboardRoute: Hashable { case settings, liquid, classic }

    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var router: NavRouter
    @EnvironmentObject private var ble: BLEManager
    @EnvironmentObject private var profile: ProfileStore
    @Environment(\.scrollToTopSignal) private var scrollToTop
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(NoopVisualStyle.burgundyKey) private var burgundy = false
    @AppStorage(DayCycleMode.storageKey) private var cycle = DayCycleMode.sleepOnset.rawValue
    @AppStorage(LiveSessionPrefs.betaKey) private var liveSessions = true
    @State private var showHealthspan = false
    @State private var startLive = false
    @State private var sleep: Double?
    @State private var sleepDay: String?
    @State private var recovery: LiquidTodayView.ChargeDisplay = .noData
    @State private var strain: Double?
    @State private var age: Double?
    @State private var workouts: [WorkoutRow] = []
    @State private var delta: Int?

    @State private var summary: DaySummary?
    @State private var night: CachedSleepSession?

    private let lavender = WhoopieMetric.sleep.color
    private let mint = WhoopieMetric.recovery.color
    private let ruby = WhoopieMetric.strain.color
    private var stacked: Bool { burgundy || typeSize.isAccessibilitySize }
    private var dayKey: String { repo.today?.day ?? Repository.logicalDayKey(Date()) }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header.id("overview")
                    ActiveWorkoutIndicatorSection()
                    scores
                    if let summary {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(summary.title).whoopieDisplay(.title3)
                            if !summary.detail.isEmpty {
                                Text(summary.detail).font(.subheadline).foregroundStyle(StrandPalette.textSecondary)
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .whoopieCard()
                        .accessibilityElement(children: .combine)
                    }
                    dayEvents
                    WhoopieStressPreview()
                }
                .padding(.horizontal, WhoopieTheme.gutter)
                .padding(.bottom, 32)
                .frame(maxWidth: 620)
                .frame(maxWidth: .infinity)
            }
            .onChange(of: scrollToTop) { _, _ in
                withAnimation { reader.scrollTo("overview", anchor: .top) }
            }
        }
        .navigationDestination(for: DashboardRoute.self) { route in
            switch route {
            case .settings: SettingsView()
            case .liquid: LiquidTodayView()
            case .classic: TodayView()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .refreshable {
            if ble.state.historyReady { ble.syncNow() }
            await repo.refresh()
        }
        .task(id: "\(repo.refreshSeq)-\(dayKey)-\(cycle)") { await load() }
        .sheet(isPresented: $showHealthspan) { HealthspanSheet() }
        .fullScreenCover(isPresented: $startLive) { LiveSessionView(onClose: { startLive = false }) }
    }

    private var header: some View {
        VStack(alignment: burgundy ? .center : .leading, spacing: 6) {
            HStack {
                Menu {
                    Picker("Appearance", selection: $burgundy) {
                        Text("Black").tag(false)
                        Text("Burgundy").tag(true)
                    }
                    NavigationLink(value: DashboardRoute.settings) { Label("Settings", systemImage: "gear") }
                    NavigationLink(value: DashboardRoute.liquid) { Label("Liquid Today", systemImage: "sun.horizon") }
                    NavigationLink(value: DashboardRoute.classic) { Label("Classic Today", systemImage: "square.grid.2x2") }
                } label: {
                    Image(systemName: "person.crop.circle.fill").font(.title).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Profile and dashboards")
                Spacer()
                Text("VITÆ").font(.caption.bold()).tracking(4)
                Spacer()
                Button { router.openDevices() } label: { WhoopieDeviceLabel() }
                    .accessibilityHint("Manage devices")
            }
            .foregroundStyle(.white)
            Text(burgundy ? "Your daily rhythm" : "Today")
                .whoopieDisplay(.largeTitle)
                .accessibilityAddTraits(.isHeader)
            // Scores roll over with the logical day, so the date does too.
            Text(hubDay(dayKey) ?? .now, format: .dateTime.weekday(.wide).month(.wide).day())
                .foregroundStyle(StrandPalette.textSecondary).font(.subheadline)
        }
    }

    private var scores: some View {
        let layout = stacked ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        return layout {
            score("Sleep", lavender, sleepCaption, .sleep) { size in
                WhoopieScoreOrb(metric: .sleep, value: sleep, size: size)
            }
            score("Recovery", mint, recoveryCaption, .metric(HeroRingMetric.charge)) { size in
                WhoopieScoreOrb(metric: .recovery, value: recovery.pct, size: size)
            }
            score("Strain", ruby, strain == nil ? String(localized: "No data") : String(localized: "Out of 21"),
                  .metric(HeroRingMetric.effort)) { size in
                WhoopieScoreOrb(metric: .strain, value: strain, size: size)
            }
        }
    }

    private func score<Orb: View>(_ title: LocalizedStringKey, _ color: Color, _ caption: String,
                                  _ route: TabRoute, @ViewBuilder orb: @escaping (CGFloat) -> Orb) -> some View {
        let layout = stacked ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 6))
        return NavigationLink(value: route) {
            layout {
                if stacked {
                    orb(124)
                } else {
                    GeometryReader { box in
                        // The particle field has a wide empty margin, so neighbours may share it.
                        orb(min(172, box.size.width * 1.32))
                            .position(x: box.size.width / 2, y: box.size.height / 2)
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxHeight: 132)
                }
                VStack(alignment: stacked ? .leading : .center, spacing: 3) {
                    Text(title).font(stacked ? .title3.weight(.semibold) : .subheadline.weight(.semibold))
                        .foregroundStyle(color)
                    Text(caption).font(stacked ? .subheadline : .caption)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .multilineTextAlignment(stacked ? .leading : .center)
                }
                .accessibilitySortPriority(1)
                if stacked {
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                if stacked { Rectangle().fill(NoopVisualStyle.divider).frame(height: 1) }
            }
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(WhoopiePressStyle())
    }

    private var sleepCaption: String {
        if let sleepDay, sleepDay != dayKey {
            return TodayView.carriedCaption(priorDayKey: sleepDay, todayKey: dayKey)
        }
        guard let minutes = repo.today?.totalSleepMin else { return sleep == nil ? String(localized: "No data") : String(localized: "Sleep score") }
        return hubDuration(minutes.rounded())
    }

    private var recoveryCaption: String {
        if case .carried(_, let caption) = recovery { return caption }
        if case .scored = recovery {
            if let delta { return String(localized: "\(delta.formatted(.number.sign(strategy: .always()))) pts") }
            return String(localized: "Today")
        }
        return recovery.stateLabel
    }

    private var dayEvents: some View {
        VStack(spacing: 8) {
            HStack {
                Text("My day").whoopieDisplay(.title2).accessibilityAddTraits(.isHeader)
                Spacer()
                Menu {
                    Button { router.openJournal() } label: { Label("Log journal", systemImage: "book") }
                    NavigationLink(value: TabRoute.workouts) { Label("Workouts", systemImage: "figure.run") }
                    if liveSessions {
                        Button { startLive = true } label: { Label("Start a live session", systemImage: "waveform.path.ecg") }
                    }
                } label: {
                    Image(systemName: "plus").font(.body.weight(.semibold)).foregroundStyle(.white)
                        .frame(width: 34, height: 34).background { NoopActionFill(Circle(), fill: WhoopieTheme.action) }
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Daily actions")
            }
            WhoopieGroup {
                NavigationLink(value: TabRoute.sleep) {
                    WhoopieRow(title: Text("Sleep"), symbol: "moon.fill", tint: lavender,
                               detail: night.map { span($0.effectiveStartTs, $0.endTs) } ?? "", value: sleepCaption, orb: .sleep)
                }
                ForEach(workouts.indices, id: \.self) { index in
                    let workout = workouts[index]
                    NavigationLink(value: TabRoute.workouts) {
                        WhoopieRow(title: Text(WorkoutSource.displaySport(workout.sport)),
                                   symbol: WorkoutTypeIconography.systemSymbolName(for: workout.sport), tint: ruby,
                                   detail: span(workout.startTs, workout.endTs),
                                   value: hubDuration((workout.durationS ?? Double(workout.endTs - workout.startTs)) / 60))
                    }
                }
                if workouts.isEmpty {
                    NavigationLink(value: TabRoute.workouts) {
                        WhoopieRow(title: Text("Workouts"), symbol: "figure.run", tint: ruby,
                                   detail: String(localized: "View history"))
                    }
                }
                Button { router.openJournal() } label: {
                    WhoopieRow(title: Text("Journal"), symbol: "book.pages.fill", tint: StrandPalette.textPrimary,
                               detail: String(localized: "Log habits, mood and notes"))
                }
                Button { showHealthspan = true } label: {
                    WhoopieRow(title: Text("Healthspan"), symbol: "heart.fill", tint: mint,
                               detail: String(localized: "VITÆ Age"),
                               value: age?.formatted(.number.precision(.fractionLength(1))) ?? "—")
                }
            }
        }
    }

    private func span(_ start: Int, _ end: Int) -> String {
        guard end > start else { return "" }
        // Two times rather than an interval style, which adds both dates once a night crosses midnight.
        return [start, end].map { AppClock.hourMinute(unix: $0) }.joined(separator: " – ")
    }

    private func load() async {
        let key = dayKey
        let day = repo.today
        let now = Date()
        let calendar = Calendar.current
        let base = Repository.localDayKey(now) == key ? now : Repository.logicalDay(now)
        let start = calendar.startOfDay(for: base)
        let priorKey = Repository.localDayKey(calendar.date(byAdding: .day, value: -1, to: start) ?? start)
        let previous = repo.days.last { $0.day == priorKey }
        let nights = RecoveryScorer.calibrationNights(nightlyHrv: repo.chargeBaselines?.hrvHistory.values ?? [],
            dayKeys: repo.chargeBaselines?.hrvHistory.dayKeys ?? [], hasRecovery: day?.recovery != nil)
        let prior = TodayView.lastScoredRecoveryDay(days: repo.days, selectedDayKey: key, isToday: true,
            todayScored: day?.recovery != nil, isCalibrating: nights != nil)

        async let sleepHistory = repo.exploreSeries(key: "sleep_performance", source: Repository.whoopSource, days: 14)
        async let ageHistory = repo.exploreSeries(key: "body_age", source: Repository.whoopSource)
        async let rows = repo.workoutRows(days: 3)
        // The longest session that ended today is the night; naps stay out of the time range.
        async let nights24 = repo.sleepSessions(from: Int(start.timeIntervalSince1970) - 43_200,
                                                to: Int(start.timeIntervalSince1970) + 86_400)
        let onset = DayCycleMode.persisted(cycle) == .sleepOnset
            ? await repo.exploreSeries(key: DayCycleIntelligenceIntegration.onsetKey, source: Repository.whoopSource, days: 3) : []
        let from = onset.last { $0.day == key }.map { Int($0.value) } ?? Int(start.timeIntervalSince1970)
        let next = Repository.localDayKey(calendar.date(byAdding: .day, value: 1, to: start) ?? now)
        let end = onset.last { $0.day == next }.map { Int($0.value) } ?? Int(now.timeIntervalSince1970)
        let samples = await repo.hrSamples(from: from, to: max(from, end - 1), limit: 200_000)
        let maxHR = profile.effortHRmax
        let resting = day?.restingHr.map(Double.init) ?? StrainScorer.defaultRestingHR
        let method = PuffinExperiment.effortMethod
        let sex = profile.sex
        let live = await Task.detached(priority: .utility) {
            StrainScorer.strain(samples, maxHR: maxHR, restingHR: resting, method: method, sex: sex)
        }.value
        let (scores, ages, activities, sessions) = await (sleepHistory, ageHistory, rows, nights24)
        guard !Task.isCancelled else { return }
        let last = scores.last { $0.day <= key }
        sleep = TodayView.freshRestScore(todayValue: last?.day == key ? last?.value : nil,
            lastDay: last?.day, lastValue: last?.value, isTodaySelected: true, todayKey: key)
        sleepDay = sleep == nil ? nil : last?.day
        recovery = .resolve(todayRecovery: day?.recovery, priorScored: prior, calibrationNights: nights, todayKey: key)
        if let current = day?.recovery, let old = previous?.recovery {
            delta = Int(current.rounded() - old.rounded())
        } else { delta = nil }
        summary = DaySummary(today: day, yesterday: previous)
        night = day?.totalSleepMin == nil ? nil : sessions
            .filter { Repository.localDayKey(Date(timeIntervalSince1970: Double($0.endTs))) == key }
            .max { $0.endTs - $0.effectiveStartTs < $1.endTs - $1.effectiveStartTs }
        strain = StrainScorer.effectiveEffort(live: live, stored: day?.strain).map { UnitFormatter.effortValue($0, scale: .whoop) }
        age = ages.last?.value
        workouts = activities.filter { $0.startTs >= from && $0.startTs < end }.sorted { $0.startTs > $1.startTs }
    }
}

private struct WhoopieBatteryStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 6)).foregroundStyle(WhoopieMetric.recovery.color)
            configuration.title.font(.caption.weight(.semibold).monospacedDigit())
        }
    }
}

/// Isolate high-frequency live updates from the orb and event hierarchy.
private struct WhoopieDeviceLabel: View {
    @EnvironmentObject private var live: LiveState

    var body: some View {
        Group {
            if live.connected, live.activeIsWhoop, let pct = live.batteryPct {
                Label("\(Int(pct.rounded()))%", systemImage: "circle.fill")
                    .labelStyle(WhoopieBatteryStyle())
                    .accessibilityLabel("Strap battery")
                    .accessibilityValue("\(Int(pct.rounded()))%")
            } else {
                Image(systemName: "applewatch")
            }
        }
        .frame(minWidth: 44, minHeight: 44)
    }
}
#endif
