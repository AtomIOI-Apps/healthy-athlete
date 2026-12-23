import SwiftUI
import AthleteKit

/// The rest timer between today's sets and the logger: time left, 15 seconds less or more, and skip.
/// Once rest is over it lights up and keeps counting how long it's been since your last set.
struct RestIsland: View {
    let lastSetAt: Date
    let restSeconds: Int
    let onAdjust: (Int) -> Void
    let onSkip: () -> Void

    private var restEnd: Date { lastSetAt.addingTimeInterval(TimeInterval(restSeconds)) }

    var body: some View {
        TimelineView(.periodic(from: lastSetAt, by: 1)) { timeline in
            // Rounded because ticks land a hair before or after the whole second.
            let now = Date(timeIntervalSince1970: timeline.date.timeIntervalSince1970 + 0.05)
            if let rest = Rest.state(lastSetAt: lastSetAt, targetSeconds: restSeconds, now: now) {
                content(rest)
            }
        }
        .task(id: restEnd) {
            let wait = restEnd.timeIntervalSinceNow
            guard wait > 0 else { return }
            try? await Task.sleep(for: .seconds(wait))
            if !Task.isCancelled { Haptics.restOver() }
        }
    }

    private func content(_ rest: RestState) -> some View {
        let isResting = !rest.isDone
        return HStack(spacing: 8) {
            adjustButton("−15", identifier: "restMinus", delta: -15, isResting: isResting)
                .opacity(isResting ? 1 : 0.35)
                .disabled(!isResting)

            VStack(spacing: 0) {
                Text(isResting ? Format.duration((rest.remaining ?? 0).rounded(.up)) : Format.duration(rest.elapsed))
                    .font(.number(.title2, weight: .heavy))
                    .foregroundStyle(isResting ? Theme.accent : .black)
                    .contentTransition(.numericText(countsDown: isResting))
                    .animation(.snappy(duration: 0.25), value: Int(rest.elapsed))
                    .accessibilityIdentifier("restTime")
                Text(isResting ? "Last set \(lastSetAt.clockTime)" : "Ready · last set \(lastSetAt.clockTime)")
                    .font(.caption)
                    .foregroundStyle(isResting ? AnyShapeStyle(.secondary) : AnyShapeStyle(.black.opacity(0.7)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .accessibilityIdentifier("lastSetTime")
            }
            .frame(maxWidth: .infinity)

            adjustButton("+15", identifier: "restPlus", delta: 15, isResting: isResting)
            if isResting {
                Button {
                    Haptics.tap()
                    onSkip()
                } label: {
                    Image(systemName: "forward.end.fill")
                        .font(.subheadline)
                        .frame(width: 44, height: 40)
                        .background(.white.opacity(0.1), in: Capsule())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Skip rest")
                .accessibilityIdentifier("restSkip")
            }
        }
        .padding(8)
        .background(alignment: .leading) {
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Color.clear
                    Theme.accent
                        .opacity(isResting ? 0.2 : 1)
                        .frame(width: geometry.size.width * (isResting ? 1 - rest.progress : 1))
                        // Short, so the screen rests between ticks instead of redrawing nonstop.
                        .animation(.easeOut(duration: 0.3), value: rest.progress)
                }
            }
            .clipShape(Capsule())
        }
        .background(Theme.raised, in: Capsule())
    }

    private func adjustButton(_ title: String, identifier: String, delta: Int, isResting: Bool) -> some View {
        Button {
            Haptics.tap()
            onAdjust(delta)
        } label: {
            Text(title)
                .font(.number(.subheadline))
                .foregroundStyle(isResting ? Color.white : .black)
                .frame(width: 54, height: 40)
                .background(isResting ? Color.white.opacity(0.1) : Color.black.opacity(0.12), in: Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(delta > 0 ? "Add 15 seconds" : "Remove 15 seconds")
        .accessibilityIdentifier(identifier)
    }
}
