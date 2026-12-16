import SwiftUI
import SwiftData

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
        .fullScreenCover(isPresented: $showWorkout) {
            if let session = activeSessions.first {
                ActiveWorkoutView(session: session, isPresented: $showWorkout)
            }
        }
    }
}
