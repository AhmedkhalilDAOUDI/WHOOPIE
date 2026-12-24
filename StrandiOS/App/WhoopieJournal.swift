#if os(iOS)
import SwiftUI
import StrandDesign
import WhoopStore

/// Daily logging against the same wake-date keys and question catalog as Insights.
struct WhoopieJournal: View {
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var router: NavRouter
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var date = Calendar.current.startOfDay(for: Date())
    @State private var items: [JournalCatalogItem] = []
    @State private var answers: [String: JournalEntry] = [:]
    @State private var logged = Set<String>()
    @State private var collapsed = Set<JournalGroup>()
    @State private var loadedDay: String?
    @State private var saving = false
    @State private var errorMessage: String?
    @State private var editing: JournalCatalogItem?
    @State private var showCalendar = false
    @State private var draft = ""
    @State private var notes = ""
    @State private var today = Calendar.current.startOfDay(for: Date())
    @State private var retry = 0

    private var day: String { Repository.localDayKey(date) }
    private var tomorrow: Date { shifted(today, by: 1) }
    private var count: Int { items.filter { answers[$0.canonical] != nil }.count }
    private var mint: Color { WhoopieMetric.recovery.color }
    private var lavender: Color { WhoopieMetric.sleep.color }
    private var ruby: Color { WhoopieMetric.strain.color }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                dateControls
                if loadedDay == day {
                    summary
                    if let errorMessage { Text(errorMessage).foregroundStyle(ruby) }
                    ForEach(JournalGroup.displayOrder, id: \.self) { group in
                        groupSection(group)
                    }
                } else if let errorMessage {
                    Text(errorMessage).foregroundStyle(ruby)
                    Button("Try again") { retry += 1 }
                } else {
                    WhoopieSkeleton(height: 120)
                }
                NavigationLink {
                    InsightsView()
                } label: {
                    Label("Edit questions, mood and insights", systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.medium))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(.white.opacity(0.08), in: Capsule())
                }
                .buttonStyle(WhoopiePressStyle())
            }
            .padding(20)
            .frame(maxWidth: 660)
            .frame(maxWidth: .infinity)
        }
        .disabled(saving)
        .background(WhoopieBackground())
        .navigationTitle("Journal")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            today = Calendar.current.startOfDay(for: Date())
            if let offset = router.pendingJournalDayOffset {
                date = shifted(today, by: -offset)
                router.pendingJournalDayOffset = nil
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            today = Calendar.current.startOfDay(for: Date())
        }
        .task(id: "\(day)-\(retry)") { await load() }
        .sheet(item: $editing) { item in numericEditor(item) }
        .sheet(isPresented: $showCalendar) {
            VStack {
                DatePicker("Wake date", selection: $date, in: ...tomorrow, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                Button("Done") { showCalendar = false }
            }
            .padding()
            .tint(mint)
            .background(WhoopieBackground())
            .presentationDetents([.medium, .large])
        }
    }

    private func shifted(_ value: Date, by offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: value) ?? value
    }

    private var dateControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { showCalendar = true } label: {
                    HStack {
                        Text(date, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
                            .whoopieDisplay(.title2)
                        Image(systemName: "calendar").foregroundStyle(lavender)
                    }
                }
                .buttonStyle(WhoopiePressStyle())
                Spacer()
                if date != today {
                    Button("Today") { date = today }.foregroundStyle(mint)
                }
            }
            ScrollViewReader { reader in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(-14...1, id: \.self) { offset in
                            let entryDate = shifted(today, by: offset)
                            let selected = entryDate == date
                            let marked = logged.contains(Repository.localDayKey(entryDate))
                            Button { date = entryDate } label: {
                                VStack(spacing: 5) {
                                    Text(entryDate, format: .dateTime.weekday(.abbreviated)).font(.caption2)
                                    Text(entryDate, format: .dateTime.day()).font(.headline.monospacedDigit())
                                    Circle().fill(marked ? mint : Color.clear).frame(width: 5, height: 5)
                                }
                                .frame(minWidth: 44, minHeight: 70)
                                .background(selected ? WhoopieTheme.action : .white.opacity(0.06),
                                            in: RoundedRectangle(cornerRadius: 15))
                            }
                            .id(entryDate)
                            .buttonStyle(WhoopiePressStyle())
                            .accessibilityLabel(Text(entryDate, style: .date))
                            .accessibilityValue(marked ? Text("Logged") : Text("No entry"))
                            .accessibilityAddTraits(selected ? .isSelected : [])
                        }
                    }
                }
                .onChange(of: date, initial: true) { _, value in reader.scrollTo(value, anchor: .center) }
            }
            Text("Choose the wake date. Log what happened the day and night before that morning.")
                .font(.footnote).foregroundStyle(StrandPalette.textSecondary)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Daily check-in").font(.headline)
                Spacer()
                Text("\(count) of \(items.count)").monospacedDigit().foregroundStyle(mint)
            }
            ProgressView(value: Double(count), total: Double(max(1, items.count))).tint(mint)
            Text("Answers save automatically. Tap a selected answer again to clear it.")
                .font(.footnote).foregroundStyle(StrandPalette.textSecondary)
            if !items.isEmpty {
                NavigationLink {
                    JournalHistory(items: items, today: today, date: $date)
                } label: {
                    Label("90-day history", systemImage: "calendar")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(mint)
                }
            }
            NavigationLink { InsightsHubView() } label: {
                Label("Explore behavior insights", systemImage: "chart.xyaxis.line")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(lavender)
            }
        }
        .whoopieCard()
    }

    @ViewBuilder private func groupSection(_ group: JournalGroup) -> some View {
        let rows = items.filter { $0.group == group }.sorted { ($0.sortIndex, $0.display) < ($1.sortIndex, $1.display) }
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    if collapsed.contains(group) { collapsed.remove(group) } else { collapsed.insert(group) }
                } label: {
                    HStack {
                        Text(group.title).font(.headline)
                        Spacer()
                        Image(systemName: collapsed.contains(group) ? "chevron.down" : "chevron.up").font(.caption)
                    }
                    .frame(minHeight: 44)
                }
                .buttonStyle(WhoopiePressStyle())
                if !collapsed.contains(group) {
                    ForEach(rows) { item in
                        Rectangle().fill(NoopVisualStyle.divider).frame(height: 1)
                        let layout = typeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                            : AnyLayout(HStackLayout(spacing: 8))
                        layout {
                            Text(verbatim: item.display).fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if item.kind.isNumeric {
                                numericButton(item)
                            } else {
                                HStack(spacing: 6) {
                                    answerButton(item, yes: false)
                                    answerButton(item, yes: true)
                                }
                            }
                        }
                        .padding(.vertical, 10)
                    }
                }
            }
        }
    }

    private func answerButton(_ item: JournalCatalogItem, yes: Bool) -> some View {
        // One selected look for both answers: "No" to alcohol is not a warning.
        let selected = answers[item.canonical]?.answeredYes == yes
        return Button {
            save(item, answer: selected ? nil : yes)
        } label: {
            Text(yes ? "Yes" : "No").font(.subheadline.bold())
                .frame(minWidth: 50, minHeight: 44)
                .foregroundStyle(selected ? Color.black : .white)
                .background(selected ? .white : .white.opacity(0.1), in: Capsule())
                .animation(StrandMotion.slide, value: selected)
        }
        .buttonStyle(WhoopiePressStyle())
        .accessibilityLabel(Text(item.display) + Text(yes ? ", Yes" : ", No"))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func numericButton(_ item: JournalCatalogItem) -> some View {
        let current = answers[item.canonical]
        let number = current?.numericValue?.formatted(.number.precision(.fractionLength(0...12))) ?? ""
        return Button {
            draft = number
            notes = current?.notes ?? ""
            editing = item
        } label: {
            Text(number.isEmpty ? String(localized: "Add value") : number + " " + (item.kind.unitLabel ?? ""))
                .foregroundStyle(lavender).font(.subheadline.weight(.medium))
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(lavender.opacity(0.12), in: Capsule())
        }
        .buttonStyle(WhoopiePressStyle())
    }

    private func numericEditor(_ item: JournalCatalogItem) -> some View {
        let value = try? Double(draft, format: .number, lenient: false)
        return NavigationStack {
            Form {
                Section(item.display) {
                    TextField(item.kind.unitLabel ?? String(localized: "Value"), text: $draft)
                        .keyboardType(.decimalPad)
                    TextField("Notes", text: $notes, axis: .vertical)
                }
                if answers[item.canonical] != nil {
                    Button("Clear answer", role: .destructive) { save(item, answer: nil) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(WhoopieBackground())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { editing = nil } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if let value, value.isFinite { save(item, answer: true, value: value) }
                    }
                    .disabled(value?.isFinite != true)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func load() async {
        let key = day
        errorMessage = nil
        loadedDay = nil
        do {
            guard let store = await repo.storeHandle() else { throw CocoaError(.fileReadUnknown) }
            let entries = try await store.journalEntries(deviceId: Repository.journalDeviceId, from: key, to: key)
            let dates = await repo.nativeJournalDays(from: Repository.localDayKey(shifted(today, by: -14)),
                                                     to: Repository.localDayKey(tomorrow))
            let imported = await repo.importedJournalEntries()
            guard !Task.isCancelled, key == day else { return }
            var seen = Set<String>()
            let questions = imported.map(\.question).filter { seen.insert($0).inserted }
            items = JournalCatalogStore().resolvedItems(imported: questions)
            answers = Dictionary(uniqueKeysWithValues: entries.map { ($0.question, $0) })
            logged = dates
            loadedDay = key
        } catch {
            guard !Task.isCancelled, key == day else { return }
            errorMessage = String(localized: "Couldn’t read this journal. Please try again.")
        }
    }

    // Use the repository's native source and throwing store operations so a failed write
    // never appears selected. Imported history stays untouched.
    private func save(_ item: JournalCatalogItem, answer: Bool?, value: Double? = nil) {
        guard !saving, loadedDay == day else { return }
        let key = day
        let question = item.canonical
        let note = value == nil ? answers[question]?.notes : (notes.isEmpty ? nil : notes)
        let entry = answer.map { JournalEntry(day: key, question: question, answeredYes: $0, notes: note, numericValue: value) }
        saving = true
        editing = nil
        errorMessage = nil
        Task {
            defer { saving = false }
            do {
                guard let store = await repo.storeHandle() else { throw CocoaError(.fileWriteUnknown) }
                if let entry {
                    try await store.upsertJournal([entry], deviceId: Repository.journalDeviceId)
                } else {
                    try await store.deleteJournal(deviceId: Repository.journalDeviceId, day: key, question: question)
                }
                repo.insightsCache = nil
                guard day == key else { return }
                answers[question] = entry
                if answers.isEmpty { logged.remove(key) } else { logged.insert(key) }
            } catch {
                errorMessage = String(localized: "Couldn’t save this answer. Please try again.")
            }
        }
    }
}

/// Ninety local wake dates. A missing response never counts as a negative answer.
private struct JournalHistory: View {
    let items: [JournalCatalogItem]
    let today: Date
    @Binding var date: Date
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var selection: String
    @State private var history: [String: [String: JournalEntry]] = [:]
    @State private var loaded = false

    init(items: [JournalCatalogItem], today: Date, date: Binding<Date>) {
        self.items = items
        self.today = today
        self._date = date
        self._selection = State(initialValue: items.first?.canonical ?? "")
    }

    private var days: [Date] {
        (0..<90).reversed().compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: today) }
    }

    private func tile(_ value: Date) -> some View {
        let answer = history[selection]?[Repository.localDayKey(value)]
        let tint = answer.map { $0.answeredYes ? WhoopieMetric.recovery.color : WhoopieMetric.sleep.color }
        let label = answer.map { entry in
            entry.numericValue?.formatted() ?? (entry.answeredYes ? String(localized: "Yes") : String(localized: "No"))
        } ?? String(localized: "No entry")
        return Button {
            date = value
            dismiss()
        } label: {
            VStack(spacing: 4) {
                Text(value, format: .dateTime.day()).font(.caption.weight(.medium))
                Circle().fill(tint ?? .clear).frame(width: 6, height: 6)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(tint?.opacity(0.17) ?? Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(WhoopiePressStyle())
        .accessibilityLabel(Text(value, style: .date))
        .accessibilityValue(Text(label))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Picker("Behavior", selection: $selection) {
                    ForEach(items) { item in Text(verbatim: item.display).tag(item.canonical) }
                }
                .pickerStyle(.menu)
                .tint(.white)
                if loaded {
                    let values = history[selection]?.values.map(\.answeredYes) ?? []
                    HStack {
                        Text("Yes · \(values.filter { $0 }.count)").foregroundStyle(WhoopieMetric.recovery.color)
                        Text("No · \(values.filter { !$0 }.count)").foregroundStyle(WhoopieMetric.sleep.color)
                        Text("No entry · \(90 - values.count)").foregroundStyle(StrandPalette.textSecondary)
                    }
                    .font(.caption.bold())
                    Text("Includes imported and local answers. Select a day to log or edit a local response.")
                        .font(.footnote).foregroundStyle(StrandPalette.textSecondary)
                    let months = Dictionary(grouping: days) { Calendar.current.dateInterval(of: .month, for: $0)?.start ?? $0 }
                    ForEach(months.keys.sorted(by: >), id: \.self) { month in
                        Text(month, format: .dateTime.month(.wide).year()).font(.headline)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
                            ForEach(months[month] ?? [], id: \.self) { day in tile(day) }
                        }
                    }
                } else {
                    WhoopieSkeleton(height: 240)
                }
            }.padding(18)
        }
        .background { WhoopieBackground() }
        .navigationTitle("Last 90 days")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let keys = Set(days.map { Repository.localDayKey($0) })
            let entries = await repo.journalEntries(days: 92)
            guard !Task.isCancelled else { return }
            var result: [String: [String: JournalEntry]] = [:]
            for entry in entries where keys.contains(entry.day) {
                result[entry.question, default: [:]][entry.day] = entry
            }
            history = result
            loaded = true
        }
    }
}
#endif
