import Foundation

public enum Notes {
    /// A "next time" note shows as a reminder only in sessions that started after it was
    /// written. A note you write mid-workout is saved for next time and doesn't pop up
    /// as a reminder in the same workout.
    public static func showAsReminder(note: String, writtenAt: Date?, sessionStartedAt: Date) -> Bool {
        guard !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let writtenAt else { return false }
        return writtenAt < sessionStartedAt
    }
}
