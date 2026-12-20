// Views/Client/Stream/StreamView+Zoom.swift
// Mirage
//
// Zoom: rests fitted or filling the view, pinches anywhere in between and beyond, and always pans after the pointer.

#if os(iOS)
import MirageKit
import UIKit

extension StreamView {
    /// The zoom at which the picture covers the whole view.
    var fillScale: CGFloat {
        let fitted = fittedRect
        guard fitted.width > 0, fitted.height > 0 else { return 1 }
        return max(bounds.width / fitted.width, bounds.height / fitted.height)
    }

    private var maximumScale: CGFloat { max(fillScale, 1) * 4 }

    /// Back to fit or fill, as chosen, centered on the pointer.
    func resetZoom() {
        zoom(to: zoomsToFill ? fillScale : 1)
        isAtRestingZoom = true
    }

    /// The zoom this display was left at, or its resting zoom when there's none.
    func restoreZoom(_ scale: CGFloat?) {
        guard let scale else { return resetZoom() }
        isAtRestingZoom = false
        // Before the first layout there's nothing to clamp against; layoutSubviews centers it then.
        guard bounds.size != .zero else { zoomScale = scale; return }
        zoom(to: scale)
    }

    func zoom(to scale: CGFloat) {
        let fitted = fittedRect
        let size = CGSize(width: fitted.width * scale, height: fitted.height * scale)
        setZoom(scale, origin: CGPoint(x: bounds.midX - pointer.x * size.width, y: bounds.midY - pointer.y * size.height))
    }

    /// Never pans past the picture's edges; a side smaller than the view stays centered.
    func setZoom(_ scale: CGFloat, origin: CGPoint) {
        zoomScale = min(max(scale, 1), maximumScale)
        let fitted = fittedRect
        let size = CGSize(width: fitted.width * zoomScale, height: fitted.height * zoomScale)
        func clamp(_ value: CGFloat, length: CGFloat, within: CGFloat) -> CGFloat {
            length <= within ? (within - length) / 2 : min(0, max(within - length, value))
        }
        zoomOrigin = CGPoint(x: clamp(origin.x, length: size.width, within: bounds.width),
                             y: clamp(origin.y, length: size.height, within: bounds.height))
        setNeedsLayout()
    }

    /// Keeps the pointer in view, panning when it nears an edge of a picture larger than the view.
    func followPointer() {
        let rect = pictureRect
        guard rect.width > bounds.width + 0.5 || rect.height > bounds.height + 0.5 else { return }
        let point = viewPoint(pointer)
        let margin = min(80, min(bounds.width, bounds.height) / 6)
        var origin = zoomOrigin
        if point.x < margin { origin.x += margin - point.x }
        if point.x > bounds.width - margin { origin.x -= point.x - (bounds.width - margin) }
        if point.y < margin { origin.y += margin - point.y }
        if point.y > bounds.height - margin { origin.y -= point.y - (bounds.height - margin) }
        if origin != zoomOrigin { setZoom(zoomScale, origin: origin) }
    }

    /// Moving on past an edge, a finger's width further, carries the pointer onto the next display.
    func pushAgainstEdges(_ raw: CGPoint, in rect: CGRect) {
        let threshold: CGFloat = 70
        edgePush.x = raw.x > 1 ? max(edgePush.x, 0) + (raw.x - 1) * rect.width
            : raw.x < 0 ? min(edgePush.x, 0) + raw.x * rect.width : 0
        edgePush.y = raw.y > 1 ? max(edgePush.y, 0) + (raw.y - 1) * rect.height
            : raw.y < 0 ? min(edgePush.y, 0) + raw.y * rect.height : 0
        let edge: DisplayArrangement.Edge? = edgePush.x > threshold ? .right : edgePush.x < -threshold ? .left
            : edgePush.y > threshold ? .bottom : edgePush.y < -threshold ? .top : nil
        guard let edge else { return }
        edgePush = .zero
        guard crossEdge(edge, edge == .left || edge == .right ? pointer.y : pointer.x) else {
            // Nothing beyond this edge: the mouse goes back to the iPad, to reach its controls.
            if RawMouse.shared.drivesPointer, RawMouse.shared.target === self { RawMouse.shared.release() }
            return
        }
        handedOff = (displayID, CACurrentMediaTime())
    }

    @objc func pinched(_ recognizer: UIPinchGestureRecognizer) {
        if recognizer.state == .began {
            // A trackpad pinch has no touches and arrives under the locked iPad pointer; it belongs to the Mac pointer's pane.
            pinchTarget = recognizer.numberOfTouches == 0 && RawMouse.shared.drivesPointer ? mouseOwner : self
        }
        let target = pinchTarget ?? self
        if recognizer.state != .began, recognizer.state != .changed { pinchTarget = nil }
        let centroid = target === self ? recognizer.location(in: self) : target.viewPoint(target.pointer)
        target.pinch(recognizer.state, scale: recognizer.scale, around: centroid)
    }

    private func pinch(_ state: UIGestureRecognizer.State, scale pinchScale: CGFloat, around centroid: CGPoint) {
        switch state {
        case .began:
            let anchor = CGPoint(x: (centroid.x - zoomOrigin.x) / zoomScale, y: (centroid.y - zoomOrigin.y) / zoomScale)
            pinchStart = PinchStart(scale: zoomScale, anchor: anchor)
            isAtRestingZoom = false
        case .changed:
            guard let start = pinchStart else { return }
            // The point under the fingers stays under them, so the pinch also pans.
            let scale = min(max(start.scale * pinchScale, 1), maximumScale)
            setZoom(scale, origin: CGPoint(x: centroid.x - start.anchor.x * scale, y: centroid.y - start.anchor.y * scale))
        default:
            pinchStart = nil
            // Close to fit or fill snaps there, and stays there through rotation.
            let fill = fillScale
            if zoomScale < 1.06 {
                setZoom(1, origin: zoomOrigin)
                isAtRestingZoom = !zoomsToFill
            } else if abs(zoomScale - fill) / fill < 0.06 {
                setZoom(fill, origin: zoomOrigin)
                isAtRestingZoom = zoomsToFill
            }
            onZoomChange(isAtRestingZoom ? nil : zoomScale)
        }
    }
}
#endif
