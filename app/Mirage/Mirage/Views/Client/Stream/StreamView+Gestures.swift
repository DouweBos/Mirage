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
        guard recognizer.state == .began || recognizer.state == .changed else { return }
        movePointer(to: normalized(recognizer.location(in: self)))
    }

    /// Clicks and drags from a trackpad or mouse arrive as indirect-pointer touches, with the button that's down.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        if isInteractive {
            if !isFirstResponder { becomeFirstResponder() }
            onActivate()
        }
        guard isInteractive, let touch = touches.first(where: { $0.type == .indirectPointer }) else {
            return super.touchesBegan(touches, with: event)
        }
        stopMomentum()
        let point = normalized(touch.location(in: self))
        let button: InputEvent.MouseButton = event?.buttonMask.contains(.secondary) == true ? .right : .left
        pointer = point
        send(.button(button, isDown: true, display: displayID, x: point.x, y: point.y))
        pressedButton = button
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isInteractive, let touch = touches.first(where: { $0.type == .indirectPointer }) else {
            return super.touchesMoved(touches, with: event)
        }
        movePointer(to: normalized(touch.location(in: self)))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard isInteractive, let touch = touches.first(where: { $0.type == .indirectPointer }) else {
            return super.touchesEnded(touches, with: event)
        }
        let point = normalized(touch.location(in: self))
        send(.button(pressedButton, isDown: false, display: displayID, x: point.x, y: point.y))
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard touches.contains(where: { $0.type == .indirectPointer }) else { return super.touchesCancelled(touches, with: event) }
        send(.button(pressedButton, isDown: false, display: displayID, x: pointer.x, y: pointer.y))
    }

    // MARK: Fingers

    @objc private func swiped(_ recognizer: UISwipeGestureRecognizer) {
        switchDisplay(recognizer.direction == .left ? 1 : -1)
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        let point = usesTouchMode ? normalized(recognizer.location(in: self)) : pointer
        click(.left, at: point)
    }

    @objc private func twoFingerTapped(_ recognizer: UITapGestureRecognizer) {
        let point = usesTouchMode ? normalized(recognizer.location(in: self)) : pointer
        click(.right, at: point)
    }

    /// Touch mode drags from where the finger lands; trackpad mode moves the pointer by the finger's travel.
    @objc private func panned(_ recognizer: UIPanGestureRecognizer) {
        let translation = recognizer.translation(in: self)
        defer { lastPanTranslation = recognizer.state == .ended ? .zero : translation }
        if usesTouchMode {
            let point = normalized(recognizer.location(in: self))
            switch recognizer.state {
            case .began:
                movePointer(to: point)
                send(.button(.left, isDown: true, display: displayID, x: point.x, y: point.y))
            case .changed:
                movePointer(to: point)
            case .ended, .cancelled:
                send(.button(.left, isDown: false, display: displayID, x: point.x, y: point.y))
            default: break
            }
            return
        }
        guard recognizer.state == .changed else {
            if recognizer.state == .began { lastPanTranslation = .zero }
            return
        }
        let rect = contentRect
        guard rect.width > 0 else { return }
        // A touch of acceleration, so crossing a large display doesn't take several swipes.
        let delta = CGPoint(x: translation.x - lastPanTranslation.x, y: translation.y - lastPanTranslation.y)
        let speed = hypot(delta.x, delta.y)
        let gain = 1.2 + min(speed / 12, 2.5)
        let next = CGPoint(x: min(max(pointer.x + delta.x * gain / (rect.width * zoomScale), 0), 1),
                           y: min(max(pointer.y + delta.y * gain / (rect.height * zoomScale), 0), 1))
        movePointer(to: next)
        followPointer()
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

    // MARK: Zoom

    @objc private func pinched(_ recognizer: UIPinchGestureRecognizer) {
        let centroid = recognizer.location(in: self)
        switch recognizer.state {
        case .began:
            let anchor = CGPoint(x: (centroid.x - zoomOffset.x) / zoomScale, y: (centroid.y - zoomOffset.y) / zoomScale)
            pinchStart = PinchStart(scale: zoomScale, offset: zoomOffset, anchor: anchor)
        case .changed:
            guard let start = pinchStart else { return }
            // The point under the fingers stays under them, so the pinch also pans.
            let scale = min(max(start.scale * recognizer.scale, 1), 4)
            setZoom(scale, offset: CGPoint(x: centroid.x - start.anchor.x * scale, y: centroid.y - start.anchor.y * scale))
        default:
            pinchStart = nil
            if zoomScale < 1.05 { setZoom(1, offset: .zero) }
        }
    }

    func setZoom(_ scale: CGFloat, offset: CGPoint) {
        zoomScale = scale
        // Never pan past the picture's edges.
        zoomOffset = CGPoint(x: min(0, max(bounds.width * (1 - scale), offset.x)), y: min(0, max(bounds.height * (1 - scale), offset.y)))
        setNeedsLayout()
    }

    /// Keeps the pointer on screen while zoomed in, panning when it nears an edge.
    private func followPointer() {
        guard zoomScale > 1 else { return }
        let point = viewPoint(pointer)
        let margin: CGFloat = 40
        var offset = zoomOffset
        if point.x < margin { offset.x += margin - point.x }
        if point.x > bounds.width - margin { offset.x -= point.x - (bounds.width - margin) }
        if point.y < margin { offset.y += margin - point.y }
        if point.y > bounds.height - margin { offset.y -= point.y - (bounds.height - margin) }
        if offset != zoomOffset { setZoom(zoomScale, offset: offset) }
    }
}

#endif
