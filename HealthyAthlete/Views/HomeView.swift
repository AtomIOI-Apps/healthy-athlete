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
                // iOS 26 shows the workout above the tab bar on every tab instead.
                if let session = activeSession, !WorkoutAccessory.isSupported {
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
                    .listRowBackground(Theme.card)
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
                    .listRowBackground(Theme.card)
                }
            }
            .themedList()
            .headerProminence(.increased)
            .navigationTitle("Healthy Athlete")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSync = true } label: { Image(systemName: sync.toolbarSymbol) }
                        .tint(.primary)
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
        Haptics.logged()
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
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(template.name).font(.system(.headline, weight: .bold))
                Text(details)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(exercises)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            Button(action: onStart) {
                Image(systemName: "play.fill")
                    .font(.title3)
                    .foregroundStyle(.black)
                    .frame(width: 50, height: 50)
                    .background(Theme.accent.gradient, in: Circle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Start \(template.name)")
            .accessibilityIdentifier("start-\(template.name)")
        }
        .padding(.vertical, 6)
        .listRowBackground(Theme.card)
    }

    private var details: String {
        let sets = template.orderedItems.reduce(0) { $0 + $1.targetSets }
        let count = "\(sets) \(sets == 1 ? "set" : "sets")"
        guard let last = (template.sessions ?? []).compactMap(\.endedAt).max() else { return count }
        return "\(count) · done \(last.formatted(.relative(presentation: .named)))"
    }

    private var exercises: String {
        let names = template.orderedItems.compactMap { $0.exercise?.name }
        return names.isEmpty ? "No exercises yet" : names.joined(separator: " · ")
    }
}

/// Home-screen live view of the workout in progress.
struct LiveWorkoutCard: View {
    let session: WorkoutSession

    @Environment(LiveWorkout.self) private var live

    var body: some View {
        let lastSet = session.lastSet
        let next = live.activeItem(in: session)
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(session.name).font(.system(.title2, weight: .bold))
                    Spacer()
                    Text(Format.duration(ctx.date.timeIntervalSince(session.startedAt)))
                        .font(.number(.headline, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                if let next {
                    Text("Next: \(next.displayName) · \(next.nextSetLabel(isWarmup: false))")
                        .font(.subheadline)
                }
                ProgressView(value: Double(session.plannedSetsDone), total: Double(max(1, session.plannedSetCount)))
                    .tint(Theme.accent)
                HStack {
                    if let rest = Rest.state(lastSetAt: lastSet?.completedAt, targetSeconds: lastSet?.restSeconds, now: ctx.date) {
                        Text(rest.isDone ? "Last set \(Format.duration(rest.elapsed)) ago" : "Rest \(Format.duration(rest.remaining ?? 0))")
                            .font(.number(.subheadline))
                            .foregroundStyle(Theme.accent)
                    } else {
                        Text("No sets logged yet").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    HStack(spacing: 4) {
                        Text("Resume")
                        Image(systemName: "chevron.right")
                    }
                    .font(.system(.subheadline, weight: .bold))
                    .foregroundStyle(Theme.accent)
                }
            }
        }
        .padding(.vertical, 8)
        .listRowBackground(Theme.card)
    }
}
