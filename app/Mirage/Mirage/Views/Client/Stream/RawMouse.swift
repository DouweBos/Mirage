// Views/Client/Stream/RawMouse.swift
// Mirage
//
// Raw movement from a mouse or trackpad (the Magic Keyboard's included). Unlike the iPad's own pointer it doesn't
// stop at the screen's edge, so the Mac's pointer can be pushed on onto the next display.

#if os(iOS)
import GameController
import UIKit

@MainActor
final class RawMouse {
    static let shared = RawMouse()

    /// The stream that moves with the mouse: the one with the keyboard.
    weak var target: StreamView?
    /// Set once movement has arrived; until then the iPad's pointer position is used, as without a mouse.
    private(set) var isDelivering = false
    private var observers: [NSObjectProtocol] = []

    private init() {
        let center = NotificationCenter.default
        observers = [
            center.addObserver(forName: .GCMouseDidBecomeCurrent, object: nil, queue: .main) { [weak self] note in
                MainActor.assumeIsolated { self?.attach(note.object as? GCMouse) }
            },
            center.addObserver(forName: .GCMouseDidStopBeingCurrent, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.isDelivering = false }
            }
        ]
        attach(GCMouse.current)
    }

    private func attach(_ mouse: GCMouse?) {
        guard let input = mouse?.mouseInput else { return }
        input.mouseMovedHandler = { [weak self] _, deltaX, deltaY in
            // GameController counts y upward; the screen counts it down.
            let delta = CGPoint(x: CGFloat(deltaX), y: CGFloat(-deltaY))
            DispatchQueue.main.async {
                guard let self else { return }
                self.isDelivering = true
                self.target?.mouseMoved(by: delta)
            }
        }
    }
}
#endif
