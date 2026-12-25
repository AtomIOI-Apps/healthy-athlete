import SwiftUI
import SwiftData
import AthleteKit

extension MuscleStatus {
    var color: Color {
        switch level {
        case .worked: Theme.worked
        case .recovering: Theme.recovering
        case .fresh: Theme.fresh
        }
    }
}

/// How every muscle is doing, from the workouts of the last two weeks and the one in progress.
struct MuscleReport {
    let now: Date
    let status: [Muscle: MuscleStatus]
    /// Exercises you did that the app can't place on the body.
    let unplaced: [Exercise]

    init(sessions: [WorkoutSession], now: Date) {
        self.now = now
        var unplaced: [Exercise] = []
        let workouts = sessions.compactMap { session -> Recovery.Workout? in
            var last: Date?
            var exercises: [(map: MuscleMap, sets: Int)] = []
            for item in session.items ?? [] {
                let working = (item.sets ?? []).filter { !$0.isWarmup }
                guard let done = working.map(\.completedAt).max() else { continue }
                if let map = item.exercise.map(\.muscles) ?? MuscleMap.guess(from: item.exerciseName) {
                    exercises.append((map, working.count))
                    last = max(last ?? done, done)
                } else if let exercise = item.exercise, !unplaced.contains(where: { $0.id == exercise.id }) {
                    unplaced.append(exercise)
                }
            }
            return last.map { Recovery.Workout(date: $0, exercises: exercises) }
        }
        status = Recovery.status(after: workouts, now: now)
        self.unplaced = unplaced.sorted { $0.name < $1.name }
    }

    subscript(muscle: Muscle) -> MuscleStatus { status[muscle] ?? MuscleStatus() }

    /// Most tired first, then in body order.
    var sorted: [Muscle] {
        Muscle.allCases.enumerated().sorted {
            (-self[$0.element].fatigue, $0.offset) < (-self[$1.element].fatigue, $1.offset)
        }.map(\.element)
    }

    /// "Today, 4.5 sets"
    func lastText(_ muscle: Muscle) -> String {
        let status = self[muscle]
        guard let date = status.lastWorked else { return "Not trained in the last \(Recovery.days) days" }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: date),
                                                   to: Calendar.current.startOfDay(for: now)).day ?? 0
        let when = days <= 0 ? "Today" : days == 1 ? "Yesterday" : "\(days) days ago"
        return "\(when), \(Format.setCount(status.lastSets))"
    }
}

/// Which muscles you trained lately and which are fresh, at the top of History.
struct MuscleCard: View {
    @Query private var sessions: [WorkoutSession]
    @State private var showAll = false
    @State private var selected: Muscle?
    @State private var showsBack = false

    init() {
        // A day extra, for workouts that started before the cutoff and ended after it.
        let start = Date().addingTimeInterval(-Double(Recovery.days + 1) * 86_400)
        _sessions = Query(filter: #Predicate<WorkoutSession> { $0.startedAt > start })
    }

    var body: some View {
        // Muscles recover while you look at them.
        TimelineView(.everyMinute) { timeline in
            let report = MuscleReport(sessions: sessions, now: max(timeline.date, Date()))
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Muscles").font(.system(.title3, weight: .bold))
                    Spacer()
                    Button("See all") { showAll = true }
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .accessibilityIdentifier("allMuscles")
                }
                // Above the body and always there, so nothing moves when you tap a muscle.
                Group {
                    if let selected {
                        MuscleRow(muscle: selected, report: report)
                    } else {
                        Text(hint(report)).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                if Figure.isAvailable {
                    figure(report)
                }
                legend
                if !report.unplaced.isEmpty {
                    Button { showAll = true } label: {
                        Text("Not counted yet: \(report.unplaced.map(\.name).joined(separator: ", "))")
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                    }
                    .foregroundStyle(Theme.accent)
                    .accessibilityHint("Pick which muscles they train")
                }
            }
            .padding(.vertical, 6)
            .buttonStyle(.borderless)
            .sheet(isPresented: $showAll) { MuscleList(report: report) }
        }
    }

    private func figure(_ report: MuscleReport) -> some View {
        VStack(spacing: 10) {
            BodyView(colors: report.status.mapValues(\.color), selected: $selected.animation(Theme.spring), showsBack: $showsBack)
                .frame(height: 360)
                .accessibilityElement()
                .accessibilityLabel("Body, \(showsBack ? "back" : "front")")
                .accessibilityValue(summary(report))
                .accessibilityIdentifier("body")
            Picker("Side", selection: $showsBack) {
                Text("Front").tag(false)
                Text("Back").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 220)
        }
        .frame(maxWidth: .infinity)
    }

    private func hint(_ report: MuscleReport) -> String {
        let fresh = report.sorted.filter { report[$0].level == .fresh }.count
        return fresh == report.sorted.count ? "Everything is fresh. Tap a muscle to see when you last trained it."
            : "\(fresh) of \(report.sorted.count) are fresh. Tap a muscle to see when you last trained it."
    }

    private func summary(_ report: MuscleReport) -> String {
        let tired = report.sorted.filter { report[$0].level != .fresh }
        return tired.isEmpty ? "Everything is fresh" : "Not fresh yet: " + tired.map(\.name).joined(separator: ", ")
    }

    private var legend: some View {
        HStack(spacing: 16) {
            key("Needs rest", Theme.worked)
            key("Recovering", Theme.recovering)
            key("Fresh", Theme.fresh)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
    }

    private func key(_ text: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(text)
        }
    }
}

/// Every muscle as a list, the most tired first.
struct MuscleList: View {
    let report: MuscleReport
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if !report.unplaced.isEmpty {
                    Section {
                        ForEach(report.unplaced) { exercise in
                            NavigationLink(exercise.name) { MusclePicker(exercise: exercise) }
                        }
                    } header: {
                        Text("Not counted yet")
                    } footer: {
                        Text("Pick what these train to see them on the body.")
                    }
                }
                Section {
                    ForEach(report.sorted, id: \.self) { MuscleRow(muscle: $0, report: report) }
                } footer: {
                    Text("Estimated from your sets and the time since. A set counts half for muscles that only help.")
                }
            }
            .sheetList()
            .navigationTitle("Muscles")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.large])
        .presentationBackground(Theme.sheet)
        .presentationDragIndicator(.visible)
    }
}

/// "Chest · Fresh in 14 hours", with when you last trained it.
struct MuscleRow: View {
    let muscle: Muscle
    let report: MuscleReport

    var body: some View {
        let status = report[muscle]
        HStack(spacing: 12) {
            Circle().fill(status.color).frame(width: 11, height: 11)
            VStack(alignment: .leading, spacing: 2) {
                Text(muscle.name).font(.headline)
                Text(report.lastText(muscle)).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(Format.recovery(status, now: report.now))
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(status.color)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("muscle-\(muscle.rawValue)")
    }
}

/// What an exercise trains: tap a muscle for main, again for helping, again for neither.
struct MusclePicker: View {
    @Bindable var exercise: Exercise

    static func summary(_ map: MuscleMap) -> String {
        let main = Muscle.allCases.filter(map.main.contains)
        let shown = main.isEmpty ? Muscle.allCases.filter(map.helping.contains) : main
        return shown.isEmpty ? "None" : shown.map(\.name).joined(separator: ", ")
    }

    var body: some View {
        let map = exercise.muscles ?? MuscleMap()
        List {
            Section {
                ForEach(Muscle.allCases, id: \.self) { muscle in
                    let role = map.main.contains(muscle) ? "Main" : map.helping.contains(muscle) ? "Helps" : ""
                    Button { cycle(muscle, in: map) } label: {
                        HStack {
                            Text(muscle.name).foregroundStyle(.primary)
                            Spacer()
                            Text(role)
                                .font(.system(.subheadline, weight: .semibold))
                                .foregroundStyle(role == "Main" ? Theme.accent : Color.secondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .tint(.primary)
                    .accessibilityValue(role.isEmpty ? "Not trained" : role)
                    .accessibilityIdentifier("pick-\(muscle.rawValue)")
                }
                .listRowBackground(Theme.card)
            } footer: {
                Text("Tap to switch between main, helps and off.")
            }
            if exercise.musclesData != nil, MuscleMap.guess(from: exercise.name) != nil {
                Section {
                    Button("Use the usual muscles") {
                        Haptics.tap()
                        exercise.muscles = nil
                    }
                }
                .listRowBackground(Theme.card)
            }
        }
        .themedList(Theme.exercises)
        .navigationTitle("Muscles")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func cycle(_ muscle: Muscle, in map: MuscleMap) {
        Haptics.tap()
        var main = map.main, helping = map.helping
        if main.remove(muscle) != nil {
            helping.insert(muscle)
        } else if helping.remove(muscle) == nil {
            main.insert(muscle)
        }
        exercise.muscles = MuscleMap(main: main, helping: helping)
    }
}
