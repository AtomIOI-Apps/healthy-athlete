import ActivityKit
import AppIntents
import AthleteKit
import Foundation

/// The workout on the Lock Screen and in the Dynamic Island. Compiled into the app, which
/// updates it, and into the HealthyAthleteLive extension, which draws it.
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// What to do now; nil once every planned set is done.
        var next: Next?
        /// Rest after the last set; nil before the first one.
        var rest: RestPeriod?
        var setsDone: Int
        var setsPlanned: Int
        /// Kept here too, so the numbers survive iOS closing the app between sets.
        var draft: SetDraft
    }

    struct Next: Codable, Hashable {
        var exercise: String
        /// "Set 2 of 3"
        var setLabel: String
        /// "Hoist"; nil = not named.
        var machine: String?
        /// "185×8 @1", the same set last time.
        var lastTime: String?
        /// "45+25", one side's plates; nil when it isn't loaded with plates or they can't make the weight.
        var plates: String?
    }

    struct RestPeriod: Codable, Hashable {
        var start: Date
        var end: Date
    }

    var sessionID: UUID
    var workoutName: String
    var startedAt: Date

    /// Tapping outside the buttons opens the workout.
    static let openURL = URL(string: "healthyathlete://workout")!
}

enum WorkoutCommand: String {
    case weightDown, weightUp, repsDown, repsUp, rir, log, restDown, restUp
}

/// A button on the Live Activity. iOS runs it in the app's process, in the background,
/// starting the app first if needed.
struct WorkoutCommandIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Change the workout in progress"
    static var isDiscoverable: Bool { false }
    /// Works without unlocking the phone.
    static var authenticationPolicy: IntentAuthenticationPolicy { .alwaysAllowed }

    @Parameter(title: "Command") var command: String
    /// The set the button was drawn for, so a double tap can't log or change the one after it.
    @Parameter(title: "Exercise") var itemID: String
    @Parameter(title: "Sets logged") var loggedSets: Int

    init() {}

    init(_ command: WorkoutCommand, draft: SetDraft) {
        self.command = command.rawValue
        itemID = draft.itemID?.uuidString ?? ""
        loggedSets = draft.loggedSets
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        if let command = WorkoutCommand(rawValue: command) {
            await WorkoutCommands.handler?(command, UUID(uuidString: itemID), loggedSets)
        }
        return .result()
    }
}

/// Set by the app at launch. The extension never runs commands itself.
@MainActor
enum WorkoutCommands {
    static var handler: (@MainActor (WorkoutCommand, _ itemID: UUID?, _ loggedSets: Int) async -> Void)?
}
