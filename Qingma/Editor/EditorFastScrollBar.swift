import UIKit

/// A scrubber above the text, so dragging it never changes the insertion point.
final class EditorFastScrollBar: UIControl {
    private static let activationSpeed: CGFloat = 650  // points per second
    private static let hideDelay: TimeInterval = 1.8
    private static let endInset: CGFloat = 32  // half the thumb's length plus 4 points
    private let editor: UITextView
    private var vertical = true
    private var hideTimer: Timer?
    private var grabOffset: CGFloat = 0
    private let handle = UIView()
    private let grip = UIImageView(image: UIImage(systemName: "equal"))

    private var axis: WritableKeyPath<CGPoint, CGFloat> { vertical ? \.y : \.x }
    private var extent: CGFloat {
        vertical ? editor.contentSize.height - editor.bounds.height : editor.contentSize.width - editor.bounds.width
    }
    private var travel: CGFloat { (vertical ? editor.bounds.height : editor.bounds.width) - 2 * Self.endInset }

    init(editor: UITextView) {
        self.editor = editor
        super.init(frame: .zero)
        isHidden = true
        isAccessibilityElement = true
        accessibilityIdentifier = "editor.fastScroll"
        accessibilityTraits = .adjustable
        handle.isUserInteractionEnabled = false
        handle.layer.cornerRadius = 8
        handle.backgroundColor = .systemBlue
        handle.layer.borderColor = UIColor.white.withAlphaComponent(0.5).cgColor
        handle.layer.borderWidth = 0.5
        grip.tintColor = .white
        grip.contentMode = .scaleAspectFit
        handle.addSubview(grip)
        addSubview(handle)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func didScroll() {
        if editor.isDragging {
            let velocity = editor.panGestureRecognizer.velocity(in: editor)
            revealIfFast(velocity)
        }
        guard !isHidden else { return }
        updatePosition()
        if !isTracking { postponeHide() }
    }

    // UIScrollViewDelegate supplies points/ms, unlike UIPanGestureRecognizer's points/s.
    func willEndDragging(velocity: CGPoint, target: inout CGPoint) {
        let pointsPerSecond = CGPoint(x: velocity.x * 1000, y: velocity.y * 1000)
        guard revealIfFast(pointsPerSecond) else { return }
        let current = editor.contentOffset[keyPath: axis]
        let distance = target[keyPath: axis] - current
        let excessSpeed = abs(pointsPerSecond[keyPath: axis]) - Self.activationSpeed
        let multiplier = 1 + min(1.5, excessSpeed / 1000)
        target[keyPath: axis] = min(extent, max(0, current + distance * multiplier))
        updatePosition()
        postponeHide()
    }

    @discardableResult
    private func revealIfFast(_ velocity: CGPoint) -> Bool {
        let useVertical = abs(velocity.y) >= abs(velocity.x)
        guard max(abs(velocity.x), abs(velocity.y)) >= Self.activationSpeed else { return false }
        if useVertical {
            guard editor.contentSize.height > editor.bounds.height + 1 else { return false }
        } else {
            guard !editor.textContainer.widthTracksTextView,
                  editor.contentSize.width > editor.bounds.width + 1 else { return false }
        }
        guard isHidden || vertical != useVertical else { return true }
        vertical = useVertical
        isHidden = false
        accessibilityLabel = vertical ? "纵向快速滚动" : "横向快速滚动"
        editor.showsVerticalScrollIndicator = false
        editor.showsHorizontalScrollIndicator = false
        bounds.size = vertical ? CGSize(width: 44, height: 56) : CGSize(width: 56, height: 44)
        handle.frame = vertical ? CGRect(x: 24, y: 1, width: 16, height: 54)
                                : CGRect(x: 1, y: 24, width: 54, height: 16)
        grip.bounds.size = CGSize(width: 10, height: 10)
        grip.center = CGPoint(x: handle.bounds.midX, y: handle.bounds.midY)
        grip.transform = vertical ? .identity : CGAffineTransform(rotationAngle: .pi / 2)
        return true
    }

    func updatePosition() {
        guard !isHidden else { return }
        guard travel > 0, extent > 0, vertical || !editor.textContainer.widthTracksTextView else {
            hide()
            return
        }
        let fraction = max(0, min(1, editor.contentOffset[keyPath: axis] / extent))
        let offset = Self.endInset + fraction * travel
        center = vertical ? CGPoint(x: editor.frame.maxX - 22, y: editor.frame.minY + offset)
                          : CGPoint(x: editor.frame.minX + offset, y: editor.frame.maxY - 22)
        accessibilityValue = "\(Int((fraction * 100).rounded()))%"
    }

    private func postponeHide() {
        if let hideTimer {
            hideTimer.fireDate = Date(timeIntervalSinceNow: Self.hideDelay)
        } else {
            hideTimer = .scheduledTimer(timeInterval: Self.hideDelay, target: self,
                                        selector: #selector(hide), userInfo: nil, repeats: false)
        }
    }

    @objc private func hide() {
        hideTimer?.invalidate()
        hideTimer = nil
        isHidden = true
        editor.showsVerticalScrollIndicator = true
        editor.showsHorizontalScrollIndicator = !editor.textContainer.widthTracksTextView
    }

    override func beginTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        if #available(iOS 17.4, *) { editor.stopScrollingAndZooming() }
        else { editor.setContentOffset(editor.contentOffset, animated: false) }
        hideTimer?.invalidate()
        hideTimer = nil
        grabOffset = touch.location(in: superview)[keyPath: axis] - center[keyPath: axis]
        return true
    }

    override func continueTracking(_ touch: UITouch, with event: UIEvent?) -> Bool {
        guard travel > 0 else { return false }
        let point = touch.location(in: superview)[keyPath: axis] - editor.frame.origin[keyPath: axis]
        scroll(to: (point - grabOffset - Self.endInset) / travel)
        return true
    }

    override func endTracking(_ touch: UITouch?, with event: UIEvent?) { postponeHide() }
    override func cancelTracking(with event: UIEvent?) { postponeHide() }
    override func accessibilityIncrement() { scroll(to: editor.contentOffset[keyPath: axis] / extent + 0.1) }
    override func accessibilityDecrement() { scroll(to: editor.contentOffset[keyPath: axis] / extent - 0.1) }

    private func scroll(to fraction: CGFloat) {
        guard extent > 0 else { return }
        var offset = editor.contentOffset
        offset[keyPath: axis] = max(0, min(1, fraction)) * extent
        editor.setContentOffset(offset, animated: false)
    }
}
