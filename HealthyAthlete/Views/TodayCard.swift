import SwiftUI
import AthleteKit

/// The top of the Workout tab: what today's date calls for, ready to start.
struct TodayCard: View {
    let pick: TodayPick
    let weekday: Int
    let templates: [WorkoutTemplate]
    let onStart: (WorkoutTemplate) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch pick {
            case .planned(let id):
                if let template = template(id) { workout(template, reason: nil) }
            case .usual(let id):
                if let template = template(id) { workout(template, reason: "You usually do this on \(dayName(weekday))s") }
            case .done(let id, let next):
                status("\(template(id)?.name ?? "Workout") is done", symbol: "checkmark.circle.fill", tint: Theme.done, next: next)
            case .nothingPlanned(let next):
                status("Nothing planned today", symbol: "moon.zzz.fill", tint: .secondary, next: next)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .listRowBackground(Theme.card)
    }

    @ViewBuilder
    private func workout(_ template: WorkoutTemplate, reason: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(template.name)
                .font(.system(.title2, weight: .bold))
                .accessibilityIdentifier("todayTitle")
            if let reason {
                Text(reason).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        VStack(spacing: 8) {
            ForEach(template.orderedItems) { item in
                HStack(alignment: .firstTextBaseline) {
                    Text(item.exercise?.name ?? "Deleted exercise")
                    Spacer(minLength: 12)
                    Text("\(item.targetSets) × \(item.repMin == item.repMax ? "\(item.repMin)" : "\(item.repMin)–\(item.repMax)")")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
        }
        Button("Start workout") { onStart(template) }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("startToday")
    }

    private func status(_ title: String, symbol: String, tint: Color, next: TodayPick.Upcoming?) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.title)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(.headline, weight: .bold))
                    .accessibilityIdentifier("todayTitle")
                if let next, let template = template(next.id) {
                    Text("Next on \(dayName(next.weekday)): \(template.name)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("todayNext")
                }
            }
        }
    }

    private func template(_ id: UUID) -> WorkoutTemplate? { templates.first { $0.id == id } }

    // English like the rest of the app.
    private func dayName(_ weekday: Int) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US")
        return calendar.weekdaySymbols[weekday - 1]
    }
}
