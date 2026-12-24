import ActivityKit
import AthleteKit
import Observation
import SwiftData
import UIKit

/// The workout in progress as every surface sees it: which exercise is open and the numbers for
/// its next set. The workout screen and the Live Activity both read and change it here, so what
/// you pick on one shows on the other.
@MainActor
@Observable
final class LiveWorkout {
    static let shared = LiveWorkout()

    /// The exercise you opened yourself; nil follows the plan.
    var focusedItemID: UUID? { didSet { scheduleRefresh() } }
    var draft = SetDraft() { didSet { if draft != oldValue { scheduleRefresh() } } }

    @ObservationIgnored private var container: ModelContainer?
    @ObservationIgnored private var showsActivity = false
    @ObservationIgnored private var pendingRefresh: Task<Void, Never>?
    @ObservationIgnored private var runningRefresh: Task<Void, Never>?

    private init() {}

    func start(container: ModelContainer, showsActivity: Bool) {
        self.container = container
        self.showsActivity = showsActivity
        // iOS may have closed the app between sets: pick up the numbers where the activity has them.
        if let session = activeSession, let activity = Self.activity(for: session) {
            draft = activity.content.state.draft
            if activity.content.state.next != nil { focusedItemID = draft.itemID }
        }
        WorkoutCommands.handler = { [weak self] command, itemID, loggedSets in
            await self?.perform(command, itemID: itemID, loggedSets: loggedSets)
        }
        // Covers every change to the workout, including edits made straight from a screen.
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.scheduleRefresh() }
        }
    }

    // MARK: What's open

    private var activeSession: WorkoutSession? {
        var newest = FetchDescriptor<WorkoutSession>(predicate: #Predicate { $0.endedAt == nil },
                                                     sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        newest.fetchLimit = 1
        return try? container?.mainContext.fetch(newest).first
    }

    /// The exercise that's open: the one you tapped, else whatever is next.
    /// nil once every planned set is done.
    func activeItem(in session: WorkoutSession) -> SessionItem? {
        session.orderedItems.first { $0.id == focusedItemID } ?? WorkoutActions.upNext(in: session)
    }

    /// Fills in the numbers for the exercise's next set, unless they already are for that set.
    func prefill(for item: SessionItem) {
        if draft.itemID != item.id { keepDraft(leavingFor: item) }
        var next = draft
        next.follow(itemID: item.id, loggedSets: item.sets?.count ?? 0) { WorkoutActions.startingNumbers(for: item) }
        if next != draft { draft = next }
    }

    /// Opening another exercise keeps what you set on the wheels for this one.
    private func keepDraft(leavingFor other: SessionItem) {
        guard !draft.isWarmup, let context = other.modelContext,
              let item = other.session?.orderedItems.first(where: { $0.id == draft.itemID }),
              (item.sets?.count ?? 0) == draft.loggedSets,
              draft.numbers != SetNumbers(WorkoutActions.startingNumbers(for: item)) else { return }
        WorkoutActions.pick(draft.numbers, forSetAt: item.workingSetCount, of: item, in: context)
    }

    /// Chooses the numbers for a later set; nil goes back to the suggested ones.
    func pick(_ numbers: SetNumbers?, forSetAt index: Int, of item: SessionItem, in context: ModelContext) {
        WorkoutActions.pick(numbers, forSetAt: index, of: item, in: context)
        // The set can become the next one while you're choosing, by logging from the Lock Screen.
        if draft.itemID == item.id, !draft.isWarmup, index == item.workingSetCount { resetDraft(for: item) }
    }

    /// Drops what's on the wheels and goes back to the numbers the set starts with.
    func resetDraft(for item: SessionItem) {
        draft = SetDraft(itemID: item.id, loggedSets: item.sets?.count ?? 0,
                         suggestion: WorkoutActions.startingNumbers(for: item))
    }

    /// Puts the next sets on another machine, with that machine's numbers.
    func setMachine(_ machine: String?, on item: SessionItem, in context: ModelContext) {
        WorkoutActions.setMachine(machine, on: item, in: context)
        if draft.itemID == item.id { resetDraft(for: item) }
    }

    /// Logs the draft on `item`, then moves on: the same exercise until it's done, then the next one.
    @discardableResult
    func log(on item: SessionItem, in context: ModelContext) -> LoggedSet {
        let set = WorkoutActions.logSet(on: item, weight: draft.weight, reps: draft.reps, rir: draft.rir,
                                        isWarmup: draft.isWarmup, in: context)
        focusedItemID = item.isFinished && !draft.isWarmup ? nil : item.id
        if let session = item.session, let next = activeItem(in: session) { prefill(for: next) }
        return set
    }

    // MARK: Live Activity buttons

    private func perform(_ command: WorkoutCommand, itemID: UUID?, loggedSets: Int) async {
        if let context = container?.mainContext, let session = activeSession {
            let item = activeItem(in: session)
            switch command {
            case .restDown: WorkoutActions.adjustRest(by: -15, in: session, focus: item, context: context)
            case .restUp: WorkoutActions.adjustRest(by: 15, in: session, focus: item, context: context)
            default:
                if let item, item.id == itemID, (item.sets?.count ?? 0) == loggedSets {
                    prefill(for: item)
                    change(item, command, context)
                }
            }
        }
        // Also when nothing changed: the button was out of date, so redraw it.
        await refresh()
    }

    private func change(_ item: SessionItem, _ command: WorkoutCommand, _ context: ModelContext) {
        let increment = item.exercise?.weightIncrement ?? 5
        switch command {
        case .weightDown: draft.stepWeight(by: increment, up: false)
        case .weightUp: draft.stepWeight(by: increment, up: true)
        case .repsDown: draft.stepReps(up: false)
        case .repsUp: draft.stepReps(up: true)
        case .rir: draft.cycleRIR()
        case .log:
            log(on: item, in: context)
            // iOS suspends us again right after this, so ask for time to send the set to the coach.
            if UIApplication.shared.applicationState != .active { CoachSync.shared.sendInBackground() }
        case .restDown, .restUp: break
        }
    }

    // MARK: Updating the activity

    private static func activity(for session: WorkoutSession) -> Activity<WorkoutActivityAttributes>? {
        running.first { $0.attributes.sessionID == session.id }
    }

    private static var running: [Activity<WorkoutActivityAttributes>] {
        Activity<WorkoutActivityAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
    }

    /// Waits a moment, so spinning a wheel sends one update instead of one per tick.
    func scheduleRefresh() {
        guard container != nil else { return }
        pendingRefresh?.cancel()
        pendingRefresh = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            await refresh()
        }
    }

    /// Starts, updates or ends the activity to match the workout. One at a time, so an older
    /// state never lands on top of a newer one.
    func refresh() async {
        let previous = runningRefresh
        let task = Task {
            await previous?.value
            await push()
        }
        runningRefresh = task
        await task.value
    }

    private func push() async {
        let current = showsActivity ? activeSession?.id : nil
        for activity in Self.running where activity.attributes.sessionID != current {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
        guard showsActivity, let session = activeSession else { return }
        let state = state(of: session)
        // Going stale at the end of the rest makes iOS redraw it as "Ready" while the app sleeps.
        let restEnd = state.rest.map(\.end).flatMap { $0 > .now ? $0 : nil }
        let content = ActivityContent(state: state, staleDate: restEnd)
        if let activity = Self.activity(for: session) {
            if activity.content.state != state { await activity.update(content) }
        } else if UIApplication.shared.applicationState == .active, ActivityAuthorizationInfo().areActivitiesEnabled {
            // iOS only lets an app start one while it's on screen.
            let attributes = WorkoutActivityAttributes(sessionID: session.id, workoutName: session.name,
                                                       startedAt: session.startedAt)
            _ = try? Activity.request(attributes: attributes, content: content)
        }
    }

    private func plates(for item: SessionItem) -> String? {
        guard let setup = item.exercise?.plateSetup else { return nil }
        let match = Plates.match(draft.weight, setup: setup, available: PlateRack.available)
        guard match.isExact, let load = match.below, !load.perSide.isEmpty else { return nil }
        return load.shortText
    }

    private func state(of session: WorkoutSession) -> WorkoutActivityAttributes.ContentState {
        let item = activeItem(in: session)
        if let item { prefill(for: item) }
        return .init(
            next: item.map {
                .init(exercise: $0.displayName, setLabel: $0.nextSetLabel(isWarmup: draft.isWarmup),
                      machine: $0.machine,
                      lastTime: draft.isWarmup ? nil : WorkoutActions.suggestion(for: $0).lastTimeSameSet.map(Format.set),
                      plates: plates(for: $0))
            },
            rest: session.lastSet.map {
                .init(start: $0.completedAt, end: $0.completedAt.addingTimeInterval(TimeInterval($0.restSeconds)))
            },
            setsDone: session.plannedSetsDone,
            setsPlanned: session.plannedSetCount,
            draft: draft)
    }
}
