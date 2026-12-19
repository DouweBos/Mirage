// Views/Client/Stream/StreamView+Gestures.swift
// Mirage
//
// Pointer, touch, scroll and zoom. A trackpad or mouse drives the Mac pointer directly; fingers on the glass either
// click where they land (touch mode) or move the pointer like a trackpad. Two fingers scroll, pinch zooms locally.

#if os(iOS)
import MirageKit
import UIKit

extension StreamView: UIGestureRecognizerDelegate, UIPointerInteractionDelegate {
    func installGestures() {
        // The Mac draws its own cursor into the stream; the iPad's would sit on top of it.
        addInteraction(UIPointerInteraction(delegate: self))
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:))))

        let scroll = UIPanGestureRecognizer(target: self, action: #selector(scrolled(_:)))
        scroll.allowedScrollTypesMask = .all
        scroll.allowedTouchTypes = []
        addGestureRecognizer(scroll)

        let direct = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        let twoFingerTap = UITapGestureRecognizer(target: self, action: #selector(twoFingerTapped(_:)))
        twoFingerTap.numberOfTouchesRequired = 2
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        tap.require(toFail: twoFingerTap)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(panned(_:)))
        pan.maximumNumberOfTouches = 1
        let twoFingerPan = UIPanGestureRecognizer(target: self, action: #selector(twoFingerPanned(_:)))
        twoFingerPan.minimumNumberOfTouches = 2
        twoFingerPan.maximumNumberOfTouches = 2
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(pinched(_:)))
        let swipes = [UISwipeGestureRecognizer.Direction.left, .right].map { direction in
            let swipe = UISwipeGestureRecognizer(target: self, action: #selector(swiped(_:)))
            swipe.direction = direction
            swipe.numberOfTouchesRequired = 3
            return swipe
        }
        for recognizer in [twoFingerTap, tap, pan, twoFingerPan, pinch] + swipes {
            recognizer.allowedTouchTypes = direct
            recognizer.delegate = self
            addGestureRecognizer(recognizer)
        }
    }

    func pointerInteraction(_ interaction: UIPointerInteraction, styleFor region: UIPointerRegion) -> UIPointerStyle? {
        isInteractive ? .hidden() : nil
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        gestureRecognizer is UIPinchGestureRecognizer || other is UIPinchGestureRecognizer
    }

    // MARK: Trackpad and mouse

    @objc private func hovered(_ recognizer: UIHoverGestureRecognizer) {
        guard recognizer.state == .began || recognizer.state == .changed, !RawMouse.shared.drivesPointer else { return }
        movePointer(to: normalized(recognizer.location(in: self)))
    }

    /// Raw mouse movement, at the speed the iPad's own pointer would cross the picture.
    func mouseMoved(by delta: CGPoint) {
        guard isInteractive, !hasHandedOff else { return }
        let rect = pictureRect
        guard rect.width > 0, rect.height > 0 else { return }
        let gain = 1 + min(hypot(delta.x, delta.y) / 10, 2)
        let raw = CGPoint(x: pointer.x + delta.x * gain / rect.width, y: pointer.y + delta.y * gain / rect.height)
        pushAgainstEdges(raw, in: rect)
        movePointer(to: CGPoint(x: min(max(raw.x, 0), 1), y: min(max(raw.y, 0), 1)))
    }

    /// The stream a mouse or trackpad acts on: the captured one, wherever the locked iPad pointer happens to be.
    private var mouseOwner: StreamView {
        RawMouse.shared.drivesPointer ? RawMouse.shared.target ?? self : self
    }

    /// Where a mouse or trackpad acts: the pointer itself once raw movement drives it, else under the iPad's pointer.
    private func indirectPoint(_ touch: UITouch) -> CGPoint {
        RawMouse.shared.drivesPointer ? mouseOwner.pointer : normalized(touch.location(in: self))
    }

    /// In trackpad mode fingers act on the stream with the pointer, whichever pane they're on; touch mode acts where they land.
    private var fingerOwner: StreamView {
        usesTouchMode ? self : RawMouse.shared.target ?? self
    }

    /// Clicks and drags from a trackpad or mouse arrive as indirect-pointer touches, with the button that's down.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let isFinger = touches.contains { $0.type == .direct }
        // A finger in trackpad mode doesn't pull the pointer's pane over to where it landed, and nor does a click: the
        // locked iPad pointer rests over whichever pane it was locked on, while the click belongs to the Mac pointer's.
        let activated = isFinger ? self : mouseOwner
        if isInteractive, !isFinger || fingerOwner === self {
            if !activated.isFirstResponder { _ = activated.becomeFirstResponder() }
            activated.onActivate()
        }
        guard isInteractive, let touch = touches.first(where: { $0.type == .indirectPointer }) else {
            return super.touchesBegan(touches, with: event)
        }
        stopMomentum()
        // A click on a stream takes the mouse back after it was given to the iPad.
        if RawMouse.shared.target == nil { RawMouse.shared.capture(self) }
        let owner = mouseOwner
        let point = indirectPoint(touch)
        let button: InputEvent.MouseButton = event?.buttonMask.contains(.secondary) == true ? .right : .left
        owner.pointer = point
        send(.button(button, isDown: true, display: owner.displayID, x: point.x, y: point.y))
        pressedButton = button
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isInteractive, let touch = touches.first(where: { $0.type == .indirectPointer }) else {
            return super.touchesMoved(touches, with: event)
        }
        // Raw movement already moves the pointer while dragging.
        guard !RawMouse.shared.drivesPointer else { return }
        movePointer(to: normalized(touch.location(in: self)))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isInteractive, let touch = touches.first(where: { $0.type == .indirectPointer }) else {
            return super.touchesEnded(touches, with: event)
        }
        let point = indirectPoint(touch)
        send(.button(pressedButton, isDown: false, display: mouseOwner.displayID, x: point.x, y: point.y))
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard touches.contains(where: { $0.type == .indirectPointer }) else { return super.touchesCancelled(touches, with: event) }
        let owner = mouseOwner
        send(.button(pressedButton, isDown: false, display: owner.displayID, x: owner.pointer.x, y: owner.pointer.y))
    }

    // MARK: Fingers

    @objc private func swiped(_ recognizer: UISwipeGestureRecognizer) {
        switchDisplay(recognizer.direction == .left ? 1 : -1)
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        let owner = fingerOwner
        owner.click(.left, at: usesTouchMode ? normalized(recognizer.location(in: self)) : owner.pointer)
    }

    @objc private func twoFingerTapped(_ recognizer: UITapGestureRecognizer) {
        let owner = fingerOwner
        owner.click(.right, at: usesTouchMode ? normalized(recognizer.location(in: self)) : owner.pointer)
    }

    /// Touch mode drags from where the finger lands; trackpad mode moves the pointer by the finger's travel.
    @objc private func panned(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: self)
        defer { lastPanTranslation = recognizer.state == .ended ? .zero : translation }
        if usesTouchMode {
            let point = normalized(recognizer.location(in: self))
            switch recognizer.state {
            case .began:
                movePointer(to: point, follows: false)
                send(.button(.left, isDown: true, display: displayID, x: point.x, y: point.y))
            case .changed:
                movePointer(to: point, follows: false)
            case .ended, .cancelled:
                send(.button(.left, isDown: false, display: displayID, x: point.x, y: point.y))
            default: break
            }
            return
        }
        guard recognizer.state == .changed else {
            if recognizer.state == .began {
                lastPanTranslation = .zero
                handedOff = nil
            }
            return
        }
        // The rest of a swipe that carried the pointer onto another pane moves it there.
        fingerOwner.fingerMoved(by: CGPoint(x: translation.x - lastPanTranslation.x, y: translation.y - lastPanTranslation.y))
    }

    private func fingerMoved(by delta: CGPoint) {
        // Until the pane the pointer crossed to takes over, the rest of the swipe isn't this display's.
        guard !hasHandedOff else { return }
        let rect = pictureRect
        guard rect.width > 0 else { return }
        // A touch of acceleration, so crossing a large display doesn't take several swipes.
        let gain = 1.2 + min(hypot(delta.x, delta.y) / 12, 2.5)
        let raw = CGPoint(x: pointer.x + delta.x * gain / rect.width, y: pointer.y + delta.y * gain / rect.height)
        pushAgainstEdges(raw, in: rect)
        movePointer(to: CGPoint(x: min(max(raw.x, 0), 1), y: min(max(raw.y, 0), 1)))
    }

    @objc private func twoFingerPanned(_ recognizer: UIPanGestureRecognizer) {
        // While zooming, the pinch owns two fingers.
        if let pinchStart, abs(zoomScale - pinchStart.scale) > 0.05 { return }
        scroll(recognizer)
    }

    @objc private func scrolled(_ recognizer: UIPanGestureRecognizer) {
        scroll(recognizer)
    }

    private func scroll(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: self)
        switch recognizer.state {
        case .began:
            stopMomentum()
            lastScrollTranslation = translation
            send(.scroll(dx: 0, dy: 0, phase: .began))
        case .changed:
            let delta = CGPoint(x: translation.x - lastScrollTranslation.x, y: translation.y - lastScrollTranslation.y)
            lastScrollTranslation = translation
            send(.scroll(dx: delta.x, dy: delta.y, phase: .changed))
        case .ended:
            send(.scroll(dx: 0, dy: 0, phase: .ended))
            let velocity = recognizer.velocity(in: self)
            startMomentum(MomentumScroller(velocityX: velocity.x, velocityY: velocity.y))
        case .cancelled, .failed:
            send(.scroll(dx: 0, dy: 0, phase: .ended))
        default: break
        }
    }

    // MARK: Momentum

    private func startMomentum(_ scroller: MomentumScroller) {
        guard !scroller.isFinished else { return }
        momentum = scroller
        lastMomentumTime = CACurrentMediaTime()
        send(.scroll(dx: 0, dy: 0, phase: .momentumBegan))
        let link = CADisplayLink(target: self, selector: #selector(stepMomentum(_:)))
        link.add(to: .main, forMode: .common)
        momentumLink = link
    }

    @objc private func stepMomentum(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        defer { lastMomentumTime = now }
        guard var scroller = momentum, let delta = scroller.step(interval: now - lastMomentumTime) else {
            stopMomentum()
            return
        }
        momentum = scroller
        send(.scroll(dx: delta.dx, dy: delta.dy, phase: .momentum))
    }

    func stopMomentum() {
        guard momentumLink != nil else { return }
        momentumLink?.invalidate()
        momentumLink = nil
        momentum = nil
        send(.scroll(dx: 0, dy: 0, phase: .momentumEnded))
    }
}

#endif
