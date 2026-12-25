import SwiftUI
import SwiftData
import AthleteKit

private struct Month: Identifiable {
    let start: Date
    let sessions: [WorkoutSession]
    var id: Date { start }
}

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }, sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]

    var body: some View {
        NavigationStack {
            List {
                if !sessions.isEmpty {
                    Section { MuscleCard() }
                        .listRowBackground(Theme.card)
                }
                ForEach(months) { month in
                    Section {
                        ForEach(month.sessions) { session in
                            NavigationLink { SessionDetailView(session: session) } label: {
                                SessionRow(session: session)
                            }
                            .listRowBackground(Theme.card)
                        }
                        .onDelete { offsets in
                            for i in offsets { context.delete(month.sessions[i]) }
                            try? context.save()
                        }
                    } header: {
                        Text(month.start.formatted(.dateTime.month(.wide).year()))
                    }
                }
            }
            .themedList(Theme.history)
            .overlay {
                if sessions.isEmpty {
                    ContentUnavailableView("No workouts yet", systemImage: "calendar",
                                           description: Text("Finished workouts show up here."))
                }
            }
            .headerProminence(.increased)
            .navigationTitle("History")
        }
    }

    private var months: [Month] {
        let calendar = Calendar.current
        return Dictionary(grouping: sessions) { calendar.dateInterval(of: .month, for: $0.startedAt)?.start ?? $0.startedAt }
            .map { Month(start: $0.key, sessions: $0.value.sorted { $0.startedAt > $1.startedAt }) }
            .sorted { $0.start > $1.start }
    }
}

private struct SessionRow: View {
    let session: WorkoutSession

    var body: some View {
        let sets = session.allSets.map(\.value).filter { !$0.isWarmup }
        HStack(spacing: 14) {
            VStack(spacing: 0) {
                Text(session.startedAt.formatted(.dateTime.day())).font(.number(.title2))
                Text(session.startedAt.formatted(.dateTime.weekday(.abbreviated)))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(session.name).font(.system(.headline, weight: .bold))
                Text("\(duration) · \(sets.count) \(sets.count == 1 ? "set" : "sets") · \(Int(Format.volume(sets)).formatted()) lb")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }

    private var duration: String {
        let end = session.endedAt ?? Date()
        return "\(Int(end.timeIntervalSince(session.startedAt) / 60)) min"
    }
}

struct SessionDetailView: View {
    @Bindable var session: WorkoutSession
    @State private var editingSet: LoggedSet?

    var body: some View {
        let recaps = session.recaps
        List {
            Section {
                LabeledContent("Started", value: session.startedAt.formatted(date: .abbreviated, time: .shortened))
                if let end = session.endedAt {
                    LabeledContent("Finished", value: end.clockTime)
                }
            }
            .listRowBackground(Theme.card)
            if recaps.contains(where: { !$0.progress.records.isEmpty }) {
                Section {
                    RecordList(recaps: recaps).padding(.vertical, 6)
                }
                .listRowBackground(Theme.card)
            }
            ForEach(session.orderedItems.filter { !($0.sets ?? []).isEmpty }) { item in
                let machines = item.machinesUsed
                Section([item.displayName, machines.count == 1 ? machines[0] : nil].compactMap(\.self).joined(separator: " · ")) {
                    ForEach(recaps.filter { $0.itemID == item.id && $0.progress.points.count > 1 }) { recap in
                        VStack(alignment: .leading, spacing: 6) {
                            if machines.count > 1 { Text(recap.machine ?? "Machine not named").font(.headline) }
                            ProgressGraph(recap: recap)
                        }
                        .padding(.vertical, 6)
                        .listRowBackground(Theme.card)
                    }
                    let working = item.orderedSets.filter { !$0.isWarmup }
                    ForEach(item.orderedSets) { set in
                        SetRow(set: set, number: set.isWarmup ? nil : (working.firstIndex { $0.id == set.id } ?? 0) + 1,
                               machine: machines.count > 1 ? set.machineLabel : nil)
                            .onTapGesture { editingSet = set }
                            .listRowBackground(Theme.card)
                    }
                }
            }
        }
        .themedList(Theme.history)
        .navigationTitle(session.name)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingSet) { set in EditSetView(set: set) }
    }
}

struct ExerciseListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Exercise.name) private var exercises: [Exercise]
    @State private var showNew = false
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(exercises) { exercise in
                    NavigationLink { ExerciseDetailView(exercise: exercise) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(exercise.name)
                            if !exercise.pinnedCue.isEmpty {
                                Text(exercise.pinnedCue).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }
                    .listRowBackground(Theme.card)
                }
                .onDelete { offsets in
                    // History keeps the exercise name (SessionItem.exerciseName).
                    for i in offsets { context.delete(exercises[i]) }
                    try? context.save()
                }
            }
            .themedList(Theme.exercises)
            .overlay {
                if exercises.isEmpty {
                    ContentUnavailableView("No exercises yet", systemImage: "dumbbell",
                                           description: Text("Tap + to add one, or add them while building a template."))
                }
            }
            .navigationTitle("Exercises")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { newName = ""; showNew = true } label: { Image(systemName: "plus") }
                        .tint(.primary)
                        .accessibilityLabel("New exercise")
                }
            }
            .alert("New exercise", isPresented: $showNew) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Add") {
                    let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !name.isEmpty else { return }
                    context.insert(Exercise(name: name))
                    try? context.save()
                }
            }
        }
    }
}
