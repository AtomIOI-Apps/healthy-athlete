import SwiftUI
import SwiftData
import AthleteKit

/// One exercise as a line in the list of the whole workout.
struct ExerciseRow<MenuContent: View>: View {
    let item: SessionItem
    /// The exercise the logger is on.
    let isCurrent: Bool
    let onOpen: () -> Void
    @ViewBuilder let menu: () -> MenuContent

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                SetRing(done: item.workingSetCount, target: item.targetSets)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.displayName)
                        .font(.system(.body, weight: .semibold))
                        .foregroundStyle(item.isFinished ? .secondary : .primary)
                        .lineLimit(1)
                    Text(summary)
                        .font(.number(.footnote, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .card(highlighted: isCurrent)
        .overlay {
            if isCurrent {
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Theme.accent.opacity(0.6), lineWidth: 1.5)
            }
        }
        .contextMenu { menu() }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("open-\(item.displayName)")
    }

    private var summary: String {
        let working = item.orderedSets.map(\.value).filter { !$0.isWarmup }
        let sets = working.isEmpty ? "\(item.targetText) reps" : Format.sets(working)
        return [item.machine, sets].compactMap(\.self).joined(separator: " · ")
    }
}

/// The exercise you're on: its plan, notes and today's sets. The name stays put; the rest scrolls if it must.
struct ExerciseCard<MenuContent: View>: View {
    let item: SessionItem
    let session: WorkoutSession
    let onFold: () -> Void
    let onEditSet: (LoggedSet) -> Void
    let onEditUpcoming: (UpcomingSet) -> Void
    let onNote: (Exercise) -> Void
    let onUseTarget: () -> Void
    let onMachine: () -> Void
    let onForm: () -> Void
    @ViewBuilder let menu: () -> MenuContent

    @Environment(\.modelContext) private var context
    @State private var contentHeight: CGFloat = .infinity

    var body: some View {
        let last = WorkoutActions.lastPerformance(of: item.exercise, on: item.machine, excluding: session)

        VStack(alignment: .leading, spacing: 0) {
            header
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        notes
                        if let target = item.coachTargetText { coachTarget(target) }
                        setTable(lastDate: last?.sessionStartedAt)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, Self.fade)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                // Only as tall as it needs to be, which leaves the rest to the wheels.
                .frame(maxHeight: contentHeight)
                .mask {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: Self.fade)
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Self.fade)
                    }
                }
                .onAppear { proxy.scrollTo(nextSetID, anchor: Self.nextSetAnchor) }
                .onChange(of: item.sets?.count ?? 0) { _, _ in
                    withAnimation(Theme.spring) { proxy.scrollTo(nextSetID, anchor: Self.nextSetAnchor) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var nextSetID: String { "next-set" }
    /// Near the bottom, clear of the fade.
    private static var nextSetAnchor: UnitPoint { UnitPoint(x: 0.5, y: 0.92) }
    /// Rows fade out over this much at the edges when they don't all fit.
    private static var fade: CGFloat { 12 }

    private var header: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(item.displayName)
                    .font(.system(.title2, weight: .bold))
                    .accessibilityIdentifier("currentExercise")
                Text("\(item.workingSetCount)/\(item.targetSets) sets · \(item.repRangeText) reps · rest \(Format.duration(TimeInterval(item.restSeconds)))")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("plan-\(item.displayName)")
                HStack(spacing: 16) {
                    if let machine = item.machine { machineButton(machine) }
                    if item.exercise?.example != nil { FormButton(exerciseName: item.displayName, action: onForm) }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture(perform: onFold)
            .accessibilityAction(named: "All exercises", onFold)
            Spacer(minLength: 0)
            if let exercise = item.exercise {
                Button { onNote(exercise) } label: { headerIcon("square.and.pencil") }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Note for next time")
                    .accessibilityIdentifier("note-\(item.displayName)")
            }
            Menu { menu() } label: { headerIcon("ellipsis") }
                .accessibilityLabel("More for \(item.displayName)")
                .accessibilityIdentifier("menu-\(item.displayName)")
        }
    }

    private func machineButton(_ machine: String) -> some View {
        Button(action: onMachine) {
            HStack(spacing: 5) {
                Text(machine).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold))
            }
            .font(.system(.subheadline, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Machine: \(machine)")
        .accessibilityIdentifier("machine-\(item.displayName)")
    }

    private func headerIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .frame(width: 40, height: 40)
            .background(Theme.raised, in: Circle())
    }

    @ViewBuilder
    private var notes: some View {
        if let exercise = item.exercise {
            if !exercise.pinnedCue.isEmpty {
                Label(exercise.pinnedCue, systemImage: "pin.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.cue)
            }
            if Notes.showAsReminder(note: exercise.nextTimeNote, writtenAt: exercise.nextTimeNoteWrittenAt,
                                    sessionStartedAt: session.startedAt) {
                HStack(alignment: .firstTextBaseline) {
                    Label(exercise.nextTimeNote, systemImage: "lightbulb.fill")
                        .font(.subheadline)
                        .foregroundStyle(Theme.note)
                    Spacer(minLength: 8)
                    Button("Got it") {
                        Haptics.tap()
                        withAnimation(Theme.spring) { WorkoutActions.setNextTimeNote("", on: exercise, in: context) }
                    }
                    .font(.subheadline.bold())
                }
            } else if !exercise.nextTimeNote.isEmpty {
                Label("Next time: \(exercise.nextTimeNote)", systemImage: "arrow.uturn.right")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Tap to put the coach's numbers on the wheels.
    private func coachTarget(_ text: String) -> some View {
        Button {
            Haptics.tap()
            onUseTarget()
        } label: {
            Label {
                Text(text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true) // coach notes run to ~100 characters; never truncate
                    .accessibilityIdentifier("coachTarget-\(item.displayName)")
            } icon: {
                Image(systemName: "person.fill.checkmark")
            }
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityHint("Puts these numbers on the wheels")
    }

    // MARK: Sets

    private func setTable(lastDate: Date?) -> some View {
        let sets = item.orderedSets
        let working = sets.filter { !$0.isWarmup }
        let records = Machines.recordIndexes(today: sets.map(\.value),
                                             prior: WorkoutActions.priorSets(of: item.exercise, excluding: session))
        // Beside each set, last time's set on the same machine.
        let lastTimes = Machines.lastTimeRows(working: working.map(\.value), planned: item.targetSets - working.count,
                                              on: item.machine) {
            WorkoutActions.lastPerformance(of: item.exercise, on: $0, excluding: session)?.sets ?? []
        }
        let namesMachines = sets.contains { !Machines.same($0.machine, item.machine) }
        return VStack(spacing: 0) {
            if let lastDate {
                HStack {
                    Text("Today")
                    Spacer()
                    Text("Last time, \(lastDate.formatted(.relative(presentation: .named)))")
                        .accessibilityIdentifier("lastTime-\(item.displayName)")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)
            }
            ForEach(Array(sets.enumerated()), id: \.element.id) { index, set in
                let position = working.firstIndex { $0.id == set.id }
                Button {
                    Haptics.tap()
                    onEditSet(set)
                } label: {
                    SetRow(set: set, number: position.map { $0 + 1 }, isRecord: records.contains(index),
                           lastTime: position.flatMap { lastTimes[$0] },
                           machine: namesMachines ? set.machineLabel : nil)
                }
                .buttonStyle(PressableStyle())
                .contextMenu {
                    Button(role: .destructive) {
                        withAnimation(Theme.spring) { WorkoutActions.delete(set, in: context) }
                    } label: { Label("Delete set", systemImage: "trash") }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(position.map { "set-\($0 + 1)" } ?? "set-warmup")
            }
            if working.count < item.targetSets {
                UpcomingRows(item: item, lastTimes: lastTimes, suggest: WorkoutActions.suggester(for: item),
                             scrollID: nextSetID, onEdit: onEditUpcoming)
            }
        }
    }
}

/// Fills as sets are logged, then turns into a check.
struct SetRing: View {
    let done: Int
    let target: Int

    var body: some View {
        let isFinished = done >= target
        ZStack {
            Circle().stroke(Theme.raised, lineWidth: 3)
            Circle()
                .trim(from: 0, to: target > 0 ? min(1, CGFloat(done) / CGFloat(target)) : 0)
                .stroke(isFinished ? Theme.done : Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if isFinished {
                Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Theme.done)
            } else {
                Text("\(done)/\(target)")
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: 34, height: 34)
        .accessibilityLabel("\(done) of \(target) sets done")
    }
}

private struct SetBadge: View {
    /// nil = warm-up
    let number: Int?
    let tint: Color
    var filled = true

    var body: some View {
        Text(number.map(String.init) ?? "W")
            .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
            .foregroundStyle(filled ? .black : tint)
            .frame(width: 26, height: 26)
            .background { if filled { Circle().fill(tint) } else { Circle().strokeBorder(tint, lineWidth: 1.5) } }
    }
}

struct SetRow: View {
    let set: LoggedSet
    /// nil = warm-up
    let number: Int?
    var isRecord = false
    var lastTime: SetValue?
    /// Shown under the numbers when the exercise's sets aren't all on one machine.
    var machine: String?

    var body: some View {
        HStack(spacing: 12) {
            SetBadge(number: number, tint: number == nil ? .secondary : Theme.done, filled: number != nil)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(set.weight > 0 ? "\(Format.weight(set.weight)) × \(set.reps)" : "BW × \(set.reps)")
                        .font(.number(.title3))
                        .foregroundStyle(number == nil ? .secondary : .primary)
                    if let rir = set.rir, number != nil {
                        Text("@\(RIR.label(rir))")
                            .font(.number(.subheadline, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                if let machine {
                    Text(machine).font(.caption).foregroundStyle(.secondary)
                }
            }
            if isRecord {
                Image(systemName: "trophy.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.record)
                    .transition(.scale.combined(with: .opacity))
                    .accessibilityLabel("Best set yet")
            }
            Spacer(minLength: 8)
            if let lastTime {
                Text(Format.set(lastTime))
                    .font(.number(.footnote, weight: .medium))
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Last time \(Format.set(lastTime))")
            }
        }
        .lineLimit(1)
        .frame(minHeight: 38)
        .contentShape(Rectangle())
    }
}

/// A planned set after the next one, opened to change its numbers ahead of time.
struct UpcomingSet: Identifiable {
    let item: SessionItem
    /// Position among the working sets, 0 = the first.
    let index: Int
    let numbers: SetNumbers
    /// You picked the numbers yourself.
    let isPicked: Bool
    let lastTime: SetValue?

    var id: String { "\(item.id)-\(index)" }
}

/// The planned sets still to do. A view of its own, so spinning a wheel, which can change the
/// sets after it, only redraws these rows.
private struct UpcomingRows: View {
    let item: SessionItem
    /// By position among the working sets, each from the machine it's on.
    let lastTimes: [SetValue?]
    let suggest: ([SetValue]) -> SetSuggestion
    /// Marks the row the card scrolls to.
    let scrollID: String
    let onEdit: (UpcomingSet) -> Void

    @Environment(LiveWorkout.self) private var live

    var body: some View {
        let next = item.workingSetCount
        let picked = item.pickedSets
        let draft = live.draft
        let isCurrent = draft.itemID == item.id && draft.loggedSets == item.sets?.count && !draft.isWarmup
        let numbers = UpcomingSets.numbers(today: item.orderedSets.map(\.value), targetSets: item.targetSets,
                                           machine: item.machine, picked: picked, current: isCurrent ? draft.numbers : nil, suggest: suggest)
        // The set after the next one, so there's always one in view to change.
        let scrollOffset = min(1, numbers.count - 1)
        ForEach(Array(numbers.enumerated()), id: \.offset) { offset, numbers in
            let index = next + offset
            let lastTime = index < lastTimes.count ? lastTimes[index] : nil
            if offset == 0 {
                PlannedSetRow(number: index + 1, numbers: nil, isPicked: false, lastTime: lastTime)
                    .id(scrollOffset == 0 ? scrollID : "set-\(index)")
            } else {
                Button {
                    Haptics.tap()
                    onEdit(UpcomingSet(item: item, index: index, numbers: numbers, isPicked: picked[index] != nil,
                                       lastTime: lastTime))
                } label: {
                    PlannedSetRow(number: index + 1, numbers: numbers, isPicked: picked[index] != nil, lastTime: lastTime)
                }
                .buttonStyle(PressableStyle())
                .id(offset == scrollOffset ? scrollID : "set-\(index)")
                .accessibilityElement(children: .combine)
                .accessibilityHint("Changes this set ahead of time")
                .accessibilityIdentifier("upcoming-\(index + 1)")
            }
        }
    }
}

private struct PlannedSetRow: View {
    let number: Int
    /// nil = the next set, whose numbers are on the wheels.
    let numbers: SetNumbers?
    let isPicked: Bool
    let lastTime: SetValue?

    var body: some View {
        HStack(spacing: 12) {
            SetBadge(number: number, tint: numbers == nil ? Theme.accent : .secondary.opacity(0.6), filled: false)
            if let numbers {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(Format.load(numbers.weight)) × \(numbers.reps)")
                        .font(.number(.title3))
                        .foregroundStyle(isPicked ? .primary : .secondary)
                        .contentTransition(.numericText())
                    Text("@\(RIR.label(numbers.rir))")
                        .font(.number(.subheadline, weight: .medium))
                        .foregroundStyle(.secondary)
                    Image(systemName: "pencil")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(isPicked ? Theme.accent : .secondary)
                        .accessibilityHidden(true)
                }
            } else {
                Text("Up next")
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            Spacer(minLength: 8)
            if let lastTime {
                Text(Format.set(lastTime))
                    .font(.number(.footnote, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .frame(minHeight: 38)
        .contentShape(Rectangle())
    }
}
