import SwiftUI
import SwiftData
import AthleteKit

struct HomeView: View {
    let activeSession: WorkoutSession?
    @Binding var showWorkout: Bool

    @Environment(\.modelContext) private var context
    @Query(sort: \WorkoutTemplate.position) private var templates: [WorkoutTemplate]
    @State private var editingTemplate: WorkoutTemplate?
    @State private var confirmReplace: WorkoutTemplate??
    @State private var showSync = false
    @Environment(CoachSync.self) private var sync

    var body: some View {
        NavigationStack {
            List {
                if let session = activeSession {
                    Section {
                        LiveWorkoutCard(session: session)
                            .contentShape(Rectangle())
                            .onTapGesture { showWorkout = true }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isButton)
                            .accessibilityIdentifier("resumeWorkout")
                    } header: {
                        Text("In progress")
                    }
                }

                if !coachTemplates.isEmpty {
                    Section {
                        ForEach(coachTemplates) { template in
                            TemplateRow(template: template) { start(template) }
                                .swipeActions(edge: .trailing) {
                                    Button { editingTemplate = template } label: {
                                        Label("Edit", systemImage: "pencil")
                                    }
                                }
                        }
                    } header: {
                        Label("From Coach", systemImage: "person.fill.checkmark")
                            .accessibilityIdentifier("fromCoach")
                    } footer: {
                        Text(sync.planNote.isEmpty ? "Updated by your coach. Their next update replaces any edits here."
                             : "\(sync.planNote) · Updated by your coach. Their next update replaces any edits here.")
                    }
                }

                Section {
                    ForEach(userTemplates) { template in
                        TemplateRow(template: template) { start(template) }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) { context.delete(template); try? context.save() } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                                Button { editingTemplate = template } label: {
                                    Label("Edit", systemImage: "pencil")
                                }
                            }
                            .contextMenu {
                                Button { editingTemplate = template } label: { Label("Edit", systemImage: "pencil") }
                            }
                    }
                    .onMove(perform: move)

                    Button {
                        let t = WorkoutTemplate(name: "New Workout", position: userTemplates.count)
                        context.insert(t)
                        try? context.save()
                        editingTemplate = t
                    } label: {
                        Label("New template", systemImage: "plus")
                    }
                } header: {
                    Text("Templates")
                } footer: {
                    if templates.isEmpty {
                        Text("Add the workouts you already do, then tap Start to log against them.")
                    }
                }

                Section {
                    Button { start(nil) } label: {
                        Label("Empty workout", systemImage: "bolt")
                    }
                }
            }
            .navigationTitle("Healthy Athlete")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSync = true } label: { Image(systemName: sync.toolbarSymbol) }
                        .accessibilityLabel("Coach sync")
                        .accessibilityIdentifier("coachSync")
                }
            }
            .sheet(isPresented: $showSync) {
                NavigationStack { CoachSyncView() }
            }
            .sheet(item: $editingTemplate) { template in
                NavigationStack { TemplateEditorView(template: template) }
            }
            .confirmationDialog("Finish the current workout first?", isPresented: Binding(
                get: { confirmReplace != nil }, set: { if !$0 { confirmReplace = nil } }
            ), titleVisibility: .visible) {
                Button("Resume current workout") { confirmReplace = nil; showWorkout = true }
                Button("Finish it and start new") {
                    if let session = activeSession { WorkoutActions.finish(session, in: context) }
                    let next = confirmReplace ?? nil
                    confirmReplace = nil
                    begin(next)
                }
                Button("Cancel", role: .cancel) { confirmReplace = nil }
            }
        }
    }

    private func start(_ template: WorkoutTemplate?) {
        if activeSession != nil {
            confirmReplace = .some(template)
        } else {
            begin(template)
        }
    }

    private func begin(_ template: WorkoutTemplate?) {
        RestNotifications.requestPermission()
        WorkoutActions.start(template: template, in: context)
        showWorkout = true
    }

    private var coachTemplates: [WorkoutTemplate] { templates.filter { !$0.coachKey.isEmpty } }
    private var userTemplates: [WorkoutTemplate] { templates.filter { $0.coachKey.isEmpty } }

    private func move(from source: IndexSet, to destination: Int) {
        var ordered = userTemplates
        ordered.move(fromOffsets: source, toOffset: destination)
        for (i, t) in ordered.enumerated() { t.position = i }
        try? context.save()
    }
}

private struct TemplateRow: View {
    let template: WorkoutTemplate
    let onStart: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(template.name).font(.headline)
                Text(summary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Button("Start", action: onStart)
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("start-\(template.name)")
        }
        .padding(.vertical, 4)
    }

    private var summary: String {
        let names = template.orderedItems.compactMap { $0.exercise?.name }
        return names.isEmpty ? "No exercises yet" : names.joined(separator: " · ")
    }
}

/// Home-screen live view of the workout in progress.
struct LiveWorkoutCard: View {
    let session: WorkoutSession

    var body: some View {
        let lastSet = session.lastSet
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(session.name).font(.title3.bold())
                Spacer()
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(Format.duration(ctx.date.timeIntervalSince(session.startedAt)))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            if let item = lastSet?.item {
                Text("\(item.displayName): \(Format.set(lastSet!.value))")
                    .font(.subheadline)
            }
            LastSetLine(lastSetAt: lastSet?.completedAt, restSeconds: lastSet?.item?.restSeconds, compact: true)
            HStack {
                Text(Format.setsLogged(session.allSets.filter { !$0.isWarmup }.count))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Label("Resume", systemImage: "chevron.right")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline.bold())
                    .foregroundStyle(Theme.accent)
            }
        }
        .padding(.vertical, 6)
    }
}
