import SwiftUI
import Charts
import AthleteKit

/// One exercise you did on one machine, with its progress there so far.
struct ExerciseRecap: Identifiable {
    let itemID: UUID
    let exercise: String
    /// nil = not named.
    let machine: String?
    let progress: ExerciseProgress

    var id: String { "\(itemID)-\(machine ?? "")" }
    /// "Chest-Supported Row · Hoist"
    var name: String { [exercise, machine].compactMap(\.self).joined(separator: " · ") }
}

extension WorkoutSession {
    /// Exercises with a working set, in workout order.
    @MainActor var recaps: [ExerciseRecap] {
        orderedItems.flatMap { item in
            WorkoutActions.progress(of: item).map {
                ExerciseRecap(itemID: item.id, exercise: item.displayName, machine: $0.machine, progress: $0.progress)
            }
        }
    }
}

/// What you did, before you call it done: new records, then a graph per exercise.
struct FinishSheet: View {
    let session: WorkoutSession
    let onFinish: () -> Void
    let onDiscard: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var confirmDiscard = false

    private var working: [SetValue] { session.allSets.map(\.value).filter { !$0.isWarmup } }
    private var setsLeft: Int { max(0, session.plannedSetCount - session.plannedSetsDone) }

    var body: some View {
        let recaps = session.recaps
        ScrollView {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text(session.name).font(.system(.title2, weight: .bold))
                    if setsLeft > 0 {
                        Text("\(setsLeft) planned \(setsLeft == 1 ? "set" : "sets") left")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 10) {
                    stat("Time", Format.duration(Date().timeIntervalSince(session.startedAt)))
                    stat("Sets", "\(working.count)")
                    stat("Pounds", Int(Format.volume(working)).formatted())
                }
                if recaps.contains(where: { !$0.progress.records.isEmpty }) {
                    RecordList(recaps: recaps)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.record.opacity(0.13), in: cardShape)
                }
                ForEach(recaps) { recap in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(recap.name).font(.headline)
                            Spacer(minLength: 8)
                            Text(Format.plainSet(recap.progress.best)).font(.number(.headline))
                        }
                        if recap.progress.points.count > 1 {
                            ProgressGraph(recap: recap)
                        } else {
                            Text("Your graph starts the next time you do this.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.card, in: cardShape)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 28)
            .padding(.bottom, 12)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { actions }
        .presentationDetents([.large])
        .presentationBackground(Theme.sheet)
        .presentationDragIndicator(.visible)
    }

    private var cardShape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous) }

    private var actions: some View {
        VStack(spacing: 14) {
            if !session.allSets.isEmpty {
                Button("Finish workout", action: onFinish)
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityIdentifier("confirmFinish")
            }
            HStack {
                Button("Discard", role: .destructive) { confirmDiscard = true }
                    .foregroundStyle(.red)
                Spacer()
                Button("Keep going") { dismiss() }
            }
            .font(.system(.body, weight: .semibold))
            .padding(.horizontal, 8)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(Theme.sheet)
        .confirmationDialog("Discard this workout?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard workout", role: .destructive, action: onDiscard)
        } message: {
            Text("Its logged sets are deleted.")
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.number(.title2)).lineLimit(1).minimumScaleFactor(0.6)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.raised, in: RoundedRectangle(cornerRadius: Theme.controlRadius, style: .continuous))
    }
}

/// "2 new records", each with the set and what it beat.
struct RecordList: View {
    let recaps: [ExerciseRecap]

    private struct Row: Identifiable {
        let id: String
        let name: String
        let record: ExerciseProgress.Record
    }

    private var rows: [Row] {
        recaps.flatMap { recap in
            recap.progress.records.enumerated().map { Row(id: "\(recap.id)-\($0.offset)", name: recap.name, record: $0.element) }
        }
    }

    var body: some View {
        let rows = rows
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "trophy.fill").accessibilityHidden(true)
                Text("\(rows.count) new \(rows.count == 1 ? "record" : "records")")
            }
            .font(.system(.title3, weight: .bold))
            .foregroundStyle(Theme.record)
            ForEach(rows) { row in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.name).font(.headline)
                        Text(row.record.detail).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(Format.plainSet(row.record.set)).font(.number(.title3))
                }
            }
        }
    }
}

/// The exercise's best set per workout as a line that ends at this one.
struct ProgressGraph: View {
    let recap: ExerciseRecap

    private var progress: ExerciseProgress { recap.progress }
    private var values: [Double] { progress.points.map(\.value) }
    private var low: Double { values.min() ?? 0 }
    private var high: Double { values.max() ?? 0 }
    private var unit: String { progress.metric == .estimatedMax ? "lb" : "reps" }
    private var title: String { progress.metric == .estimatedMax ? "Estimated one-rep max" : "Most reps in a set" }

    /// The low and the high, or one label when they'd read the same.
    private var axisValues: [Double] { low.rounded() == high.rounded() ? [high] : [low, high] }

    private var domain: ClosedRange<Double> {
        let room = max((high - low) * 0.2, high * 0.02, 0.5)
        return (low - room)...(high + room)
    }

    /// Gold when this is the graph's high. More weight for fewer reps can be a record and still a dip here.
    private var lastColor: Color {
        progress.records.contains { $0.kind != .heaviest } ? Theme.record : Theme.accent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                if let change = progress.change, let text = progress.changeText {
                    HStack(spacing: 5) {
                        if text != "Same as last time" {
                            Image(systemName: change > 0 ? "arrow.up.right" : "arrow.down.right")
                                .foregroundStyle(change > 0 ? Theme.accent : Color.secondary)
                                .accessibilityHidden(true)
                        }
                        Text(text)
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
            chart.frame(height: 96)
            HStack {
                Text(progress.points.first.map { dayText($0.date) } ?? "")
                Spacer()
                Text(progress.points.last.map { dayText($0.date) } ?? "")
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)
        }
    }

    private var chart: some View {
        Chart {
            ForEach(progress.points) { point in
                LineMark(x: .value("Date", point.date), y: .value(title, point.value))
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Theme.accent)
            }
            ForEach(progress.points) { point in
                let isLast = point.id == progress.points.last?.id
                PointMark(x: .value("Date", point.date), y: .value(title, point.value))
                    .symbolSize(isLast ? 130 : 28)
                    .foregroundStyle(isLast ? lastColor : Theme.accent)
            }
        }
        .chartYScale(domain: domain)
        .chartXScale(range: .plotDimension(padding: 8))
        .chartXAxis(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing, values: axisValues) { mark in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(.white.opacity(0.1))
                AxisValueLabel {
                    if let value = mark.as(Double.self) {
                        Text("\(Int(value.rounded())) \(unit)").font(.caption.monospacedDigit())
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(recap.name), \(title.lowercased())")
        .accessibilityValue(values.map { "\(Int($0.rounded()))" }.joined(separator: ", ") + " \(unit)")
        .accessibilityIdentifier("graph-\(recap.name)")
    }

    private func dayText(_ date: Date) -> String {
        Calendar.current.isDateInToday(date) ? "Today" : date.formatted(.dateTime.month(.abbreviated).day())
    }
}
