import SwiftUI
import SwiftData
import AthleteKit

struct RootView: View {
    @Query(filter: #Predicate<WorkoutSession> { $0.endedAt == nil }, sort: \WorkoutSession.startedAt, order: .reverse)
    private var activeSessions: [WorkoutSession]
    @State private var showWorkout = false

    var body: some View {
        TabView {
            HomeView(activeSession: activeSessions.first, showWorkout: $showWorkout)
                .tabItem { Label("Workout", systemImage: "dumbbell.fill") }
            HistoryView()
                .tabItem { Label("History", systemImage: "calendar") }
            ExerciseListView()
                .tabItem { Label("Exercises", systemImage: "list.bullet") }
        }
        // Tapping the Live Activity opens the workout.
        .onOpenURL { url in
            if url == WorkoutActivityAttributes.openURL, !activeSessions.isEmpty { showWorkout = true }
        }
        .workoutAccessory(activeSessions.first) { showWorkout = true }
        .fullScreenCover(isPresented: $showWorkout) {
            ZStack {
                // Stays up while the cover slides away after finishing, when there's no session left to show.
                Color.black.ignoresSafeArea()
                if let session = activeSessions.first {
                    ActiveWorkoutView(session: session, isPresented: $showWorkout)
                }
            }
        }
    }
}

private extension View {
    /// The workout in progress, above the tab bar on every tab, like the player in Music.
    @ViewBuilder
    func workoutAccessory(_ session: WorkoutSession?, onOpen: @escaping () -> Void) -> some View {
        // Hiding the accessory reliably needs `isEnabled`, which came after 26.0.
        if #available(iOS 26.2, *) {
            tabViewBottomAccessory(isEnabled: session != nil) {
                if let session { WorkoutAccessory(session: session, onOpen: onOpen) }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
    }
}

struct WorkoutAccessory: View {
    let session: WorkoutSession
    let onOpen: () -> Void

    @Environment(LiveWorkout.self) private var live

    static var isSupported: Bool {
        if #available(iOS 26.2, *) { true } else { false }
    }

    var body: some View {
        Button {
            Haptics.tap()
            onOpen()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.title3)
                    .foregroundStyle(Theme.accent)
                VStack(alignment: .leading, spacing: 0) {
                    Text(session.name).font(.subheadline.weight(.semibold))
                    Text(nextText).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                TimelineView(.periodic(from: .now, by: 1)) { timeline in
                    clock(at: timeline.date)
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the workout")
        .accessibilityIdentifier("resumeWorkout")
    }

    private var nextText: String {
        guard let next = live.activeItem(in: session) else { return "Every planned set is done" }
        return "\(next.displayName) · \(next.nextSetLabel(isWarmup: false))"
    }

    /// Rest left, then "Ready"; the workout's length before the first set.
    @ViewBuilder
    private func clock(at now: Date) -> some View {
        let last = session.lastSet
        if let rest = Rest.state(lastSetAt: last?.completedAt, targetSeconds: last?.restSeconds, now: now) {
            Text(rest.isDone ? "Ready" : Format.duration(rest.remaining ?? 0))
                .font(.number(.headline))
                .foregroundStyle(rest.isDone ? Color.black : Theme.accent)
                .padding(.horizontal, rest.isDone ? 10 : 0)
                .padding(.vertical, 3)
                .background(rest.isDone ? Theme.accent : Color.clear, in: Capsule())
        } else {
            Text(Format.duration(now.timeIntervalSince(session.startedAt)))
                .font(.number(.headline))
                .foregroundStyle(.secondary)
        }
    }
}
