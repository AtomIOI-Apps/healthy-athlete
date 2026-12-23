import SwiftUI
import SwiftData
import AthleteKit

struct TemplateEditorView: View {
    @Bindable var template: WorkoutTemplate

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var showPicker = false
    @State private var editingItem: TemplateItem?

    var body: some View {
        Form {
            Section("Name") {
                TextField("Workout name", text: $template.name)
                    .accessibilityIdentifier("templateName")
            }
            Section {
                ForEach(template.orderedItems) { item in
                    Button { editingItem = item } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.exercise?.name ?? "Deleted exercise").foregroundStyle(.primary)
                            Text(summary(item)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete(perform: delete)
                .onMove(perform: move)

                Button { showPicker = true } label: {
                    Label("Add exercise", systemImage: "plus")
                }
                .accessibilityIdentifier("templateAddExercise")
            } header: {
                Text("Exercises")
            } footer: {
                Text(template.coachKey.isEmpty ? "Tap an exercise to set its sets, rep range and rest."
                     : "From your coach. Edits here last until their next plan update.")
            }
        }
        .themedList()
        .navigationTitle("Edit template")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { EditButton() }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { try? context.save(); dismiss() }
            }
        }
        .sheet(isPresented: $showPicker) {
            ExercisePickerView(excluded: Set(template.orderedItems.compactMap { $0.exercise?.id })) { exercise in
                let item = PlanItem(exerciseID: exercise.id, restSeconds: exercise.defaultRestSeconds)
                WorkoutActions.apply(.add(item, after: nil), to: template, in: context)
            }
        }
        .sheet(item: $editingItem) { item in
            TargetsEditor(title: item.exercise?.name ?? "Exercise", sets: item.targetSets, repMin: item.repMin,
                          repMax: item.repMax, restSeconds: item.restSeconds) { sets, lo, hi, rest in
                item.targetSets = sets
                item.repMin = lo
                item.repMax = hi
                item.restSeconds = rest
                try? context.save()
            }
        }
    }

    private func summary(_ item: TemplateItem) -> String {
        let range = item.repMin == item.repMax ? "\(item.repMin)" : "\(item.repMin)–\(item.repMax)"
        let base = "\(item.targetSets) × \(range) · rest \(Format.duration(TimeInterval(item.restSeconds)))"
        return item.coachTargetText.map { "\(base) · \($0)" } ?? base
    }

    private func delete(at offsets: IndexSet) {
        let ordered = template.orderedItems
        for i in offsets { context.delete(ordered[i]) }
        renumber(ordered.enumerated().filter { !offsets.contains($0.offset) }.map(\.element))
    }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = template.orderedItems
        ordered.move(fromOffsets: source, toOffset: destination)
        renumber(ordered)
    }

    private func renumber(_ items: [TemplateItem]) {
        for (i, item) in items.enumerated() { item.position = i }
        try? context.save()
    }
}
