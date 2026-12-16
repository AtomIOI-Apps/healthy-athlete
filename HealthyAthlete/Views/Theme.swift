import SwiftUI
import AthleteKit

enum Theme {
    static let accent = Color(red: 1.0, green: 0.55, blue: 0.15)
    static let done = Color.green
    static let card = Color(white: 0.11)
}

extension Date {
    /// "6:42 PM" in the user's locale.
    var clockTime: String { formatted(date: .omitted, time: .shortened) }
}

/// "Last set 6:42 PM · 2:15 ago" plus the rest countdown. Ticks every second.
struct LastSetLine: View {
    let lastSetAt: Date?
    let restSeconds: Int?
    var compact = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if let rest = Rest.state(lastSetAt: lastSetAt, targetSeconds: restSeconds, now: context.date) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "clock")
                        Text("Last set \(rest.lastSetAt.clockTime)")
                            .accessibilityIdentifier("lastSetTime")
                        Text("·").foregroundStyle(.secondary)
                        Text("\(Format.duration(rest.elapsed)) ago")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .font(compact ? .subheadline : .headline)

                    if let remaining = rest.remaining {
                        HStack(spacing: 8) {
                            ProgressView(value: rest.progress)
                                .tint(rest.isDone ? Theme.done : Theme.accent)
                            Text(rest.isDone ? "Rest done +\(Format.duration(-remaining))" : "Rest \(Format.duration(remaining))")
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(rest.isDone ? Theme.done : Theme.accent)
                                .frame(minWidth: 110, alignment: .trailing)
                        }
                    }
                }
            } else {
                Label("No sets logged yet", systemImage: "clock")
                    .font(compact ? .subheadline : .headline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

extension SessionItem {
    var targetText: String {
        let range = repMin == repMax ? "\(repMin)" : "\(repMin)–\(repMax)"
        return "\(targetSets) × \(range)"
    }
}
