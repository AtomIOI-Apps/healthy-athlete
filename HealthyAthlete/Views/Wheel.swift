import SwiftUI
import UIKit

/// A spinning cylinder of values with a tick per step.
///
/// Built on UIScrollView instead of the system wheel picker because that one only reports a
/// value once it stops: spin it, tap Log straight away, and the old number gets saved.
/// This one reports every value as it passes the middle.
///
/// Tap above or below the middle to step by one; tap the middle for `onTapSelected`.
struct Wheel<Value: Hashable>: UIViewRepresentable {
    let values: [Value]
    @Binding var selection: Value
    let name: String
    let identifier: String
    let label: (Value) -> String
    var onTapSelected: (() -> Void)?

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WheelView {
        let view = WheelView()
        view.accessibilityLabel = name
        view.accessibilityIdentifier = identifier
        let coordinator = context.coordinator
        view.title = { [weak coordinator] index in coordinator?.title(at: index) ?? "" }
        view.onChange = { [weak coordinator] index in coordinator?.report(index) }
        view.onTapSelected = { [weak coordinator] in coordinator?.parent.onTapSelected?() }
        view.reload(count: values.count, index: values.firstIndex(of: selection) ?? 0)
        return view
    }

    func updateUIView(_ view: WheelView, context: Context) {
        let coordinator = context.coordinator
        let valuesChanged = coordinator.parent.values != values
        coordinator.parent = self
        let index = values.firstIndex(of: selection)
        if valuesChanged {
            coordinator.current = selection
            view.reload(count: values.count, index: index ?? 0)
        } else if selection != coordinator.current, let index {
            // Changed from outside (prefill, keypad), not by this wheel's own report.
            coordinator.current = selection
            view.select(index)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: WheelView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 80, height: proposal.height ?? 132)
    }

    @MainActor
    final class Coordinator {
        var parent: Wheel
        /// The last value this wheel showed or reported.
        var current: Value

        init(_ parent: Wheel) {
            self.parent = parent
            self.current = parent.selection
        }

        func title(at index: Int) -> String {
            parent.values.indices.contains(index) ? parent.label(parent.values[index]) : ""
        }

        func report(_ index: Int) {
            guard parent.values.indices.contains(index) else { return }
            current = parent.values[index]
            parent.selection = current
        }
    }
}

final class WheelView: UIView, UIScrollViewDelegate {
    var title: (Int) -> String = { _ in "" }
    var onChange: (Int) -> Void = { _ in }
    var onTapSelected: () -> Void = {}

    private let scroll = UIScrollView()
    private let ticker = UISelectionFeedbackGenerator()
    private var labels: [Int: UILabel] = [:]
    private var spare: [UILabel] = []
    private var count = 0
    private var index = 0
    /// Only movement from the user's finger reports values and ticks.
    private var isUserDriven = false

    private let rowHeight: CGFloat = 44
    private let anglePerRow: CGFloat = 0.42
    private let font: UIFont = {
        let base = UIFont.monospacedDigitSystemFont(ofSize: 32, weight: .bold)
        return base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 32) } ?? base
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        scroll.delegate = self
        scroll.showsVerticalScrollIndicator = false
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.decelerationRate = UIScrollView.DecelerationRate(rawValue: 0.994)
        scroll.scrollsToTop = false
        scroll.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
        addSubview(scroll)
        clipsToBounds = true
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    // MARK: Values

    func reload(count: Int, index: Int) {
        self.count = count
        self.index = index
        isUserDriven = false
        labels.values.forEach { $0.removeFromSuperview() }
        labels = [:]
        setNeedsLayout()
        positionContent()
        announceValue()
    }

    /// Rolls to a value that was set elsewhere.
    func select(_ newIndex: Int) {
        guard !scroll.isTracking else { return }
        isUserDriven = false
        index = newIndex
        announceValue()
        guard bounds.height > 0, window != nil else { positionContent(); return }
        scroll.setContentOffset(scroll.contentOffset, animated: false) // stops any spin
        scroll.setContentOffset(offset(for: newIndex), animated: true)
    }

    private func step(by steps: Int) {
        let target = min(count - 1, max(0, index + steps))
        guard target != index else { return }
        ticker.selectionChanged()
        select(target)
        onChange(target)
    }

    private func announceValue() { accessibilityValue = title(index) }

    // MARK: Geometry

    override func layoutSubviews() {
        super.layoutSubviews()
        guard scroll.frame != bounds || scroll.contentSize.height != CGFloat(count) * rowHeight else { return }
        scroll.frame = bounds
        positionContent()
    }

    private func positionContent() {
        guard bounds.height > 0 else { return }
        let wasUserDriven = isUserDriven
        isUserDriven = false
        let inset = (bounds.height - rowHeight) / 2
        scroll.contentInset = UIEdgeInsets(top: inset, left: 0, bottom: inset, right: 0)
        scroll.contentSize = CGSize(width: bounds.width, height: CGFloat(count) * rowHeight)
        // Not `contentOffset =`: that leaves a roll running, which then adds its distance a second
        // time and stops on a value the wheel won't log.
        scroll.setContentOffset(offset(for: index), animated: false)
        isUserDriven = wasUserDriven
        drawRows()
    }

    private func offset(for index: Int) -> CGPoint {
        CGPoint(x: 0, y: (CGFloat(index) + 0.5) * rowHeight - bounds.height / 2)
    }

    /// Fractional row at the middle of the wheel.
    private func position(at y: CGFloat) -> CGFloat { (y + bounds.height / 2) / rowHeight - 0.5 }

    private func nearestIndex(at y: CGFloat) -> Int {
        min(count - 1, max(0, Int(position(at: y).rounded())))
    }

    /// The row drawn in the middle. Same as `index` once the wheel has stopped.
    var shownIndex: Int { nearestIndex(at: scroll.contentOffset.y) }

    private func drawRows() {
        guard count > 0, bounds.height > 0 else { return }
        let middle = position(at: scroll.contentOffset.y)
        let first = max(0, Int(middle.rounded(.down)) - 2)
        let last = min(count - 1, Int(middle.rounded(.up)) + 2)
        let visible = first <= last ? Set(first...last) : []
        for (row, label) in labels where !visible.contains(row) {
            label.removeFromSuperview()
            spare.append(label)
            labels[row] = nil
        }
        let radius = rowHeight / sin(anglePerRow)
        for row in visible {
            let label = labels[row] ?? makeLabel(for: row)
            let distance = CGFloat(row) - middle
            let angle = distance * anglePerRow
            label.bounds = CGRect(x: 0, y: 0, width: bounds.width, height: rowHeight)
            label.center = CGPoint(x: bounds.width / 2, y: scroll.contentOffset.y + bounds.height / 2 + radius * sin(angle))
            var transform = CATransform3DIdentity
            transform.m34 = -1 / 400
            transform = CATransform3DRotate(transform, -angle, 1, 0, 0)
            let scale = 1 - min(1, abs(distance)) * 0.28
            label.layer.transform = CATransform3DScale(transform, scale, scale, 1)
            label.alpha = abs(distance) < 1 ? 1 - abs(distance) * 0.6 : max(0, 0.6 - abs(distance) * 0.2)
        }
    }

    private func makeLabel(for row: Int) -> UILabel {
        let label = spare.popLast() ?? UILabel()
        label.font = font
        label.textColor = .white
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        label.text = title(row)
        scroll.addSubview(label)
        labels[row] = label
        return label
    }

    // MARK: Touch

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        let distance = gesture.location(in: self).y - bounds.height / 2
        let steps = Int((distance / rowHeight).rounded())
        if steps == 0 { onTapSelected() } else { step(by: steps) }
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        isUserDriven = true
        ticker.prepare()
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        drawRows()
        guard isUserDriven, count > 0 else { return }
        let now = nearestIndex(at: scrollView.contentOffset.y)
        guard now != index else { return }
        index = now
        ticker.selectionChanged()
        ticker.prepare()
        announceValue()
        onChange(now)
    }

    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                   targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        targetContentOffset.pointee = offset(for: nearestIndex(at: targetContentOffset.pointee.y))
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settle() }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle() }

    /// Whatever happened during the roll, stop on the value that gets logged.
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        guard !isUserDriven, abs(scroll.contentOffset.y - offset(for: index).y) > 0.5 else { return }
        scroll.setContentOffset(offset(for: index), animated: false)
    }

    private func settle() {
        guard isUserDriven else { return }
        isUserDriven = false
        scroll.setContentOffset(offset(for: index), animated: true)
    }

    // MARK: VoiceOver

    override func accessibilityIncrement() { step(by: 1) }
    override func accessibilityDecrement() { step(by: -1) }
    override func accessibilityActivate() -> Bool { onTapSelected(); return true }
}
