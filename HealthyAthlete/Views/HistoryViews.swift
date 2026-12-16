import SwiftUI
import SwiftData
import AthleteKit

struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt != nil }, sort: \WorkoutSession.startedAt, order: .reverse)
    private var sessions: [WorkoutSession]

    var body: some View {
        NavigationStack {
            List {
                ForEach(sessions) { session in
                    NavigationLink { SessionDetailView(session: session) } label: {
                        SessionRow(session: session)
                    }
                }
                .onDelete { offsets in
                    for i in offsets { context.delete(sessions[i]) }
                    try? context.save()
                }
            }
            .overlay {
                if sessions.isEmpty {
                    ContentUnavailableView("No workouts yet", systemImage: "calendar",
                                           description: Text("Finished workouts show up here."))
                }
            }
            .navigationTitle("History")
        }
    }
}

private struct SessionRow: View {
    let session: WorkoutSession

    var body: some View {
        let sets = session.allSets.map(\.value)
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(session.name).font(.headline)
                Spacer()
                Text(session.startedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text("\(duration) · \(sets.filter { !$0.isWarmup }.count) sets · \(Format.weight(Format.volume(sets))) lb")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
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
        List {
            Section {
                LabeledContent("Started", value: session.startedAt.formatted(date: .abbreviated, time: .shortened))
                if let end = session.endedAt {
                    LabeledContent("Finished", value: end.clockTime)
                }
            }
            ForEach(session.orderedItems.filter { !($0.sets ?? []).isEmpty }) { item in
                Section(item.displayName) {
                    let working = item.orderedSets.filter { !$0.isWarmup }
                    ForEach(item.orderedSets) { set in
                        SetRow(set: set, number: set.isWarmup ? nil : (working.firstIndex { $0.id == set.id } ?? 0) + 1)
                            .contentShape(Rectangle())
                            .onTapGesture { editingSet = set }
                    }
                }
            }
        }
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
                }
                .onDelete { offsets in
                    // History keeps the exercise name (SessionItem.exerciseName).
                    for i in offsets { context.delete(exercises[i]) }
                    try? context.save()
                }
            }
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
