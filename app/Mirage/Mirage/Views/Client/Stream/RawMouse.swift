// Views/Client/Stream/RawMouse.swift
// Mirage
//
// Raw movement from a mouse or trackpad (the Magic Keyboard's included). While a stream has captured it, the iPad's
// own pointer is locked, so its screen edges don't stop the Mac's pointer and only the stream decides where it goes.

#if os(iOS)
import GameController
import ObjectiveC
import UIKit

@MainActor
final class RawMouse {
    static let shared = RawMouse()

    /// The stream that moves with the mouse; `nil` gives the pointer back to the iPad.
    private(set) weak var target: StreamView?
    /// Set once movement has arrived; until then the iPad's pointer position is used, as without a mouse.
    private(set) var isDelivering = false
    private var observers: [NSObjectProtocol] = []
    private weak var lockedRoot: UIViewController?

    /// Raw movement drives the Mac's pointer, rather than where the iPad's pointer is.
    var drivesPointer: Bool { target != nil && isDelivering }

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

    func capture(_ view: StreamView) {
        target = view
        updateLock(in: view.window)
    }

    func release() {
        let window = target?.window
        target = nil
        updateLock(in: window)
    }

    func release(from view: StreamView) {
        if target === view { release() }
    }

    private func updateLock(in window: UIWindow?) {
        guard let root = window?.rootViewController ?? lockedRoot else { return }
        PointerLock.install(on: root)
        PointerLock.isWanted = target != nil
        lockedRoot = root
        root.setNeedsUpdateOfPrefersPointerLocked()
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

/// SwiftUI owns the window's root controller and has no pointer lock API, so its class gets the answer from here.
@MainActor
private enum PointerLock {
    static var isWanted = false
    private static var installed: Set<ObjectIdentifier> = []

    static func install(on root: UIViewController) {
        guard let rootClass = object_getClass(root), installed.insert(ObjectIdentifier(rootClass)).inserted else { return }
        let prefers: @convention(block) (AnyObject) -> Bool = { _ in MainActor.assumeIsolated { isWanted } }
        let selector = #selector(getter: UIViewController.prefersPointerLocked)
        let types = method_getTypeEncoding(class_getInstanceMethod(UIViewController.self, selector)!)
        class_replaceMethod(rootClass, selector, imp_implementationWithBlock(prefers), types)
    }
}
#endif
