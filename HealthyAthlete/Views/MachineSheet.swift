import SwiftUI
import SwiftData
import AthleteKit

/// Which machine the next sets go on. Each machine keeps its own last time, suggestions and best set.
struct MachineSheet: View {
    let item: SessionItem

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(LiveWorkout.self) private var live
    @State private var newName = ""
    /// A first machine name while older sets have none: are those from this machine?
    @State private var firstNamed: String?
    @State private var renaming: Renaming?
    @State private var renameText = ""
    @State private var combining: Combining?

    private struct Renaming { let old: String? }
    private struct Combining { let old: String?; let new: String }

    private var machines: [String?] { WorkoutActions.machines(for: item) }
    private var hasUnnamedSets: Bool {
        (item.exercise?.sessionItems ?? []).contains { ($0.sets ?? []).contains { $0.machine == nil } }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    // With nothing named and nothing logged there's no list to pick from yet.
                    if hasUnnamedSets || machines.contains(where: { $0 != nil }) {
                        ForEach(machines, id: \.self) { row($0) }
                    }
                    HStack {
                        TextField("Add a machine, e.g. Hoist", text: $newName)
                            .submitLabel(.done)
                            .onSubmit(add)
                            .accessibilityIdentifier("newMachine")
                        Button("Add", action: add)
                            .font(.body.bold())
                            .buttonStyle(.borderless)
                            .disabled(Machines.clean(newName) == nil)
                            .accessibilityIdentifier("addMachine")
                    }
                } footer: {
                    Text("Each machine keeps its own numbers. Sets you already logged stay on the machine they were done on.")
                }
            }
            .sheetList()
            .navigationTitle(item.displayName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .alert("Your earlier \(item.displayName) sets", isPresented: isSet($firstNamed), presenting: firstNamed) { name in
                Button("Same machine") { rename(nil, to: name); choose(name) }
                Button("Different machine") { choose(name) }
                Button("Cancel", role: .cancel) {}
            } message: { name in
                Text("Were they on \(name) too, or on a different machine?")
            }
            .alert("Machine name", isPresented: isSet($renaming), presenting: renaming) { renaming in
                TextField("Name", text: $renameText)
                Button("Cancel", role: .cancel) {}
                Button("Save") { saveName(for: renaming.old) }
            } message: { _ in
                Text("Changes it on every \(item.displayName) set from this machine.")
            }
            .alert("Combine these machines?", isPresented: isSet($combining), presenting: combining) { pair in
                Button("Combine", role: .destructive) { rename(pair.old, to: pair.new) }
                Button("Cancel", role: .cancel) {}
            } message: { pair in
                Text("You already have \(pair.new). Their sets will share one history, and you can't split them again.")
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.sheet)
    }

    private func row(_ machine: String?) -> some View {
        let isCurrent = Machines.same(machine, item.machine)
        let last = WorkoutActions.lastPerformance(of: item.exercise, on: machine, excluding: item.session)
        return HStack(spacing: 12) {
            Button { choose(machine) } label: {
                HStack(spacing: 12) {
                    Image(systemName: isCurrent ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isCurrent ? Theme.accent : .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(machine ?? "Not named").font(.system(.body, weight: .semibold)).foregroundStyle(.white)
                        if let last {
                            Text("\(last.sessionStartedAt.formatted(.relative(presentation: .named))): \(Format.sets(last.workingSets))")
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isCurrent ? .isSelected : [])
            .accessibilityIdentifier("pick-\(machine ?? "unnamed")")
            Button {
                renameText = machine ?? ""
                renaming = Renaming(old: machine)
            } label: {
                Image(systemName: "pencil").font(.body.weight(.semibold)).frame(width: 36, height: 36)
            }
            .accessibilityLabel(machine.map { "Rename \($0)" } ?? "Name this machine")
        }
        // Two buttons in one row: without this a tap anywhere presses both.
        .buttonStyle(.borderless)
    }

    private func add() {
        guard let name = Machines.clean(newName) else { return }
        if let known = machines.first(where: { $0 != nil && Machines.same($0, name) }) {
            choose(known)
        } else if hasUnnamedSets, !machines.contains(where: { $0 != nil }) {
            firstNamed = name
        } else {
            choose(name)
        }
    }

    private func choose(_ machine: String?) {
        if !Machines.same(machine, item.machine) { live.setMachine(machine, on: item, in: context) }
        Haptics.tap()
        dismiss()
    }

    private func saveName(for old: String?) {
        guard let new = Machines.clean(renameText), new != old else { return }
        if !Machines.same(old, new), let known = machines.compactMap(\.self).first(where: { Machines.same($0, new) }) {
            // One alert has to be gone before the next can show.
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                combining = Combining(old: old, new: known)
            }
        } else {
            rename(old, to: new)
        }
    }

    private func rename(_ old: String?, to new: String) {
        guard let exercise = item.exercise else { return }
        WorkoutActions.renameMachine(old, to: new, of: exercise, in: context)
        if live.draft.itemID == item.id, Machines.same(item.machine, new) { live.resetDraft(for: item) }
        Haptics.tap()
    }

    private func isSet<T>(_ value: Binding<T?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }
}
