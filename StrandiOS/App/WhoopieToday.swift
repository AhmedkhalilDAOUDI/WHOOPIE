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
    @AppStorage("whoopie.burgundy") private var burgundy = false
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

    private let lavender = WhoopieMetric.sleep.color
    private let mint = WhoopieMetric.recovery.color
    private let ruby = WhoopieMetric.strain.color
    private var stacked: Bool { burgundy || typeSize.isAccessibilitySize }
    private var dayKey: String { repo.today?.day ?? Repository.logicalDayKey(Date()) }

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header.id("overview")
                    ActiveWorkoutIndicatorSection()
                    scores
                    Button { router.openJournal() } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "book.pages.fill")
                                .font(.title3).foregroundStyle(lavender)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Journal").font(.headline)
                                Text("Log habits, mood and notes")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "square.and.pencil").font(.title3)
                        }
                        .padding(16)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                    }
                    .buttonStyle(.plain)
                    WhoopieStressPreview()
                    dayEvents
                }
                .padding(.horizontal, 18)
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
                Text("WHOOPIE").font(.caption.bold()).tracking(4)
                Spacer()
                Button { router.openDevices() } label: { WhoopieDeviceLabel() }
                    .accessibilityHint("Manage devices")
            }
            .foregroundStyle(.white)
            Text(burgundy ? "Your daily rhythm" : "Today")
                .font(.system(.largeTitle, design: burgundy ? .serif : .default, weight: .semibold))
            Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                .foregroundStyle(.secondary).font(.subheadline)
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
        let layout = stacked ? AnyLayout(HStackLayout(spacing: 10)) : AnyLayout(VStackLayout(spacing: 3))
        return NavigationLink(value: route) {
            layout {
                if stacked {
                    orb(110)
                } else {
                    GeometryReader { box in
                        orb(min(128, box.size.width, box.size.height))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxHeight: 128)
                }
                VStack(alignment: stacked ? .leading : .center, spacing: 5) {
                    Text(title).font(stacked ? .headline : .subheadline.bold()).foregroundStyle(color)
                    Text(caption).font(.caption).foregroundStyle(.secondary)
                }
                if stacked {
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").foregroundStyle(.secondary).font(.caption)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) { if stacked { Divider() } }
        }
        .buttonStyle(.plain)
    }

    private var sleepCaption: String {
        if let sleepDay, sleepDay != dayKey {
            return TodayView.carriedCaption(priorDayKey: sleepDay, todayKey: dayKey)
        }
        guard let minutes = repo.today?.totalSleepMin else { return sleep == nil ? String(localized: "No data") : String(localized: "Sleep score") }
        return Duration.seconds(Int(minutes.rounded()) * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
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
        VStack(spacing: 0) {
            HStack {
                Text("My day").font(.system(.title2, design: burgundy ? .serif : .default, weight: .semibold))
                Spacer()
                Menu {
                    Button { router.openJournal() } label: { Label("Log journal", systemImage: "book") }
                    NavigationLink(value: TabRoute.workouts) { Label("Workouts", systemImage: "figure.run") }
                    if liveSessions {
                        Button { startLive = true } label: { Label("Start a live session", systemImage: "waveform.path.ecg") }
                    }
                } label: {
                    Image(systemName: "plus").font(.title3).foregroundStyle(.white)
                        .frame(width: 36, height: 36).background(Color(red: 0.51, green: 0.11, blue: 0.24), in: Circle())
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Daily actions")
            }
            NavigationLink(value: TabRoute.sleep) { event("moon.fill", lavender, String(localized: "Sleep"), sleepCaption) }
            ForEach(workouts.indices, id: \.self) { index in
                let workout = workouts[index]
                NavigationLink(value: TabRoute.workouts) {
                    event("waveform.path.ecg", ruby, WorkoutSource.displaySport(workout.sport),
                          Date(timeIntervalSince1970: Double(workout.startTs)).formatted(date: .omitted, time: .shortened))
                }
            }
            if workouts.isEmpty {
                NavigationLink(value: TabRoute.workouts) {
                    event("figure.run", ruby, String(localized: "Workouts"), String(localized: "View history"))
                }
            }
            Button { showHealthspan = true } label: {
                event("heart", mint, String(localized: "Healthspan"),
                      age?.formatted(.number.precision(.fractionLength(1))) ?? "—")
            }
            if liveSessions {
                Button { startLive = true } label: {
                    event("dot.radiowaves.left.and.right", ruby, String(localized: "Start a live session"), "")
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func event(_ symbol: String, _ color: Color, _ title: String, _ value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 40, height: 40)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 13))
            Text(title).font(.body.weight(.medium))
            Spacer(minLength: 0)
            Text(value).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Divider() }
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
        let (scores, ages, activities) = await (sleepHistory, ageHistory, rows)
        guard !Task.isCancelled else { return }
        let last = scores.last { $0.day <= key }
        sleep = TodayView.freshRestScore(todayValue: last?.day == key ? last?.value : nil,
            lastDay: last?.day, lastValue: last?.value, isTodaySelected: true, todayKey: key)
        sleepDay = sleep == nil ? nil : last?.day
        recovery = .resolve(todayRecovery: day?.recovery, priorScored: prior, calibrationNights: nights, todayKey: key)
        if let current = day?.recovery, let old = previous?.recovery {
            delta = Int(current.rounded() - old.rounded())
        } else { delta = nil }
        strain = StrainScorer.effectiveEffort(live: live, stored: day?.strain).map { UnitFormatter.effortValue($0, scale: .whoop) }
        age = ages.last?.value
        workouts = activities.filter { $0.startTs >= from && $0.startTs < end }.sorted { $0.startTs > $1.startTs }
    }
}

/// Isolate high-frequency live updates from the orb and event hierarchy.
private struct WhoopieDeviceLabel: View {
    @EnvironmentObject private var live: LiveState

    var body: some View {
        Group {
            if live.connected, live.activeIsWhoop, let pct = live.batteryPct {
                Text("\(Int(pct.rounded()))%").font(.caption.monospacedDigit())
            } else {
                Image(systemName: "applewatch")
            }
        }
        .frame(minWidth: 44, minHeight: 44)
    }
}
#endif
