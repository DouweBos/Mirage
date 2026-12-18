// Views/Client/Stream/StreamView.swift
// Mirage
//
// Shows one stream and turns everything the user does on it into Mac input: hardware keys (Mac shortcuts included),
// the on-screen keyboard, trackpad and mouse, and touch. Gestures are in StreamView+Gestures.swift.

#if os(iOS)
import AVFoundation
import MirageKit
import UIKit

struct PinchStart {
    var scale: CGFloat
    /// The picture point under the fingers, in unscaled picture coordinates.
    var anchor: CGPoint
}

final class StreamView: UIView, UIKeyInput {
    let renderer = VideoRenderer()
    var displayID: UInt32 = 0 {
        // Shown another display, as after a crossing: start afresh where the Mac's pointer landed.
        didSet { if oldValue != displayID { edgePush = .zero; handedOff = nil; lastLocalPointer = 0 } }
    }
    var send: (InputEvent) -> Void = { _ in }
    /// Three-finger swipes switch displays: +1 next, -1 previous.
    var switchDisplay: (Int) -> Void = { _ in }
    /// ⌘V: the system's own paste, so reading the clipboard doesn't ask the user first.
    var onPaste: () -> Void = {}
    /// A pinch ended: the zoom relative to fit, or `nil` at fit or fill.
    var onZoomChange: (CGFloat?) -> Void = { _ in }
    /// Called when a touch lands, so a split knows which pane to send the keyboard to.
    var onActivate: () -> Void = {}
    /// Whether this view takes the keyboard when it appears; a split's other pane doesn't.
    var takesFocus = true
    var isInteractive = true {
        didSet { gestureRecognizers?.forEach { $0.isEnabled = isInteractive } }
    }
    /// Direct touches click where they land; otherwise the screen works like a trackpad.
    var usesTouchMode = false
    /// The picture's aspect, from the display until the first frame says otherwise.
    var contentAspect: CGFloat = 16 / 10 {
        didSet { setNeedsLayout() }
    }
    /// Rests zoomed in to fill the view instead of fitted inside it.
    var zoomsToFill = false {
        didSet { if oldValue != zoomsToFill { resetZoom() } }
    }
    /// The pointer was pushed past an edge of the display, at this position along it.
    var crossEdge: (DisplayArrangement.Edge, Double) -> Bool = { _, _ in false }

    // Shared with the gesture handlers.
    /// Relative to the picture fitted in the view: 1 fits, `fillScale` fills.
    var zoomScale: CGFloat = 1
    /// The picture's top left in the view.
    var zoomOrigin = CGPoint.zero
    /// At fit or fill, as chosen, rather than where a pinch left it; such a zoom follows rotation and resizing.
    var isAtRestingZoom = true
    var laidOutGeometry: (size: CGSize, aspect: CGFloat) = (.zero, 0)
    var edgePush = CGPoint.zero
    /// Crossed onto another display: the rest of that motion isn't this display's, until it shows another or a moment passes.
    var handedOff: (display: UInt32, at: CFTimeInterval)?
    var hasHandedOff: Bool {
        guard let handedOff else { return false }
        return handedOff.display == displayID && CACurrentMediaTime() - handedOff.at < 1
    }
    var lastLocalPointer: CFTimeInterval = 0
    let pictureLayer = CALayer()
    var pointer = CGPoint(x: 0.5, y: 0.5)
    var pressedButton = InputEvent.MouseButton.left
    var momentum: MomentumScroller?
    var momentumLink: CADisplayLink?
    var lastMomentumTime: CFTimeInterval = 0
    var pinchStart: PinchStart?
    var lastPanTranslation = CGPoint.zero
    var lastScrollTranslation = CGPoint.zero
    private var heldKeys: Set<UInt16> = []
    private var showsSoftKeyboard = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        clipsToBounds = true
        pictureLayer.masksToBounds = true
        pictureLayer.cornerRadius = Theme.Radius.card
        pictureLayer.cornerCurve = .continuous
        pictureLayer.backgroundColor = UIColor.black.cgColor
        pictureLayer.addSublayer(renderer.layer)
        layer.addSublayer(pictureLayer)
        renderer.onSizeChange = { [weak self] size in
            guard size.height > 0 else { return }
            self?.contentAspect = size.width / size.height
        }
        installGestures()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if laidOutGeometry.size != bounds.size || laidOutGeometry.aspect != contentAspect {
            let wasEmpty = laidOutGeometry.size == .zero
            laidOutGeometry = (bounds.size, contentAspect)
            if isAtRestingZoom { resetZoom() } else if wasEmpty { zoom(to: zoomScale) } else { setZoom(zoomScale, origin: zoomOrigin) }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        pictureLayer.frame = pictureRect
        renderer.layer.frame = pictureLayer.bounds
        renderer.layer.sublayers?.forEach { $0.frame = renderer.layer.bounds }
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, isInteractive, takesFocus { becomeFirstResponder() }
        if window == nil { RawMouse.shared.release(from: self) }
    }

    // MARK: Coordinates

    /// The picture fitted inside the view, before any zoom.
    var fittedRect: CGRect {
        AVMakeRect(aspectRatio: CGSize(width: contentAspect, height: 1), insideRect: bounds)
    }

    /// Where the picture is drawn now.
    var pictureRect: CGRect {
        let fitted = fittedRect
        return CGRect(x: zoomOrigin.x, y: zoomOrigin.y, width: fitted.width * zoomScale, height: fitted.height * zoomScale)
    }

    /// A view point as a position on the Mac's display, clamped to its edges.
    func normalized(_ point: CGPoint) -> CGPoint {
        let rect = pictureRect
        guard rect.width > 0, rect.height > 0 else { return CGPoint(x: 0.5, y: 0.5) }
        return CGPoint(x: min(max((point.x - rect.minX) / rect.width, 0), 1), y: min(max((point.y - rect.minY) / rect.height, 0), 1))
    }

    /// A display position as a point in the view, for following the pointer while zoomed.
    func viewPoint(_ normalized: CGPoint) -> CGPoint {
        let rect = pictureRect
        return CGPoint(x: rect.minX + normalized.x * rect.width, y: rect.minY + normalized.y * rect.height)
    }

    /// Moves the Mac's pointer; a zoomed-in picture pans to keep it in view unless a finger is on it.
    func movePointer(to normalized: CGPoint, follows: Bool = true) {
        pointer = normalized
        lastLocalPointer = CACurrentMediaTime()
        send(.pointerMove(display: displayID, x: normalized.x, y: normalized.y))
        if follows { followPointer() }
    }

    /// The Mac reported its pointer here; follow it unless it's this view moving it.
    func macPointerMoved(to normalized: CGPoint) {
        guard CACurrentMediaTime() - lastLocalPointer > 0.5 else { return }
        pointer = normalized
        followPointer()
    }

    func click(_ button: InputEvent.MouseButton, at normalized: CGPoint) {
        movePointer(to: normalized, follows: false)
        send(.button(button, isDown: true, display: displayID, x: normalized.x, y: normalized.y))
        send(.button(button, isDown: false, display: displayID, x: normalized.x, y: normalized.y))
    }

    // MARK: Hardware keyboard

    override var canBecomeFirstResponder: Bool { isInteractive }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became {
            handedOff = nil
            RawMouse.shared.capture(self)
        }
        return became
    }

    override func resignFirstResponder() -> Bool {
        releaseKeys()
        return super.resignFirstResponder()
    }

    func releaseKeys() {
        guard !heldKeys.isEmpty else { return }
        heldKeys = []
        send(.releaseAll)
    }

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let unhandled = presses.filter { !handle($0, isDown: true) }
        if !unhandled.isEmpty { super.pressesBegan(unhandled, with: event) }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let unhandled = presses.filter { !handle($0, isDown: false) }
        if !unhandled.isEmpty { super.pressesEnded(unhandled, with: event) }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        let unhandled = presses.filter { !handle($0, isDown: false) }
        if !unhandled.isEmpty { super.pressesCancelled(unhandled, with: event) }
    }

    /// Sends the key as the Mac key it is; not passing it on keeps it from also arriving as typed text.
    private func handle(_ press: UIPress, isDown: Bool) -> Bool {
        guard isInteractive, let key = press.key, let code = MacKeyCode.fromHIDUsage(key.keyCode.rawValue) else { return false }
        // Left to the system, ⌘V becomes `paste(_:)`, which may read the clipboard without a prompt.
        if Self.isPaste(key), canPerformAction(#selector(paste(_:)), withSender: nil) { return false }
        if Self.passThroughCommand(for: key) != nil { return true }
        if isDown { heldKeys.insert(code) } else { heldKeys.remove(code) }
        send(.key(keyCode: code, isDown: isDown, modifiers: Self.modifiers(key.modifierFlags)))
        return true
    }

    // MARK: Paste

    private static func isPaste(_ key: UIKey) -> Bool {
        key.modifierFlags.intersection([.command, .control, .alternate, .shift]) == .command
            && key.charactersIgnoringModifiers.lowercased() == "v"
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        // Asking what's there, without reading it, doesn't prompt.
        if action == #selector(paste(_:)) { return isInteractive && (UIPasteboard.general.hasStrings || UIPasteboard.general.hasImages) }
        return super.canPerformAction(action, withSender: sender)
    }

    override func paste(_ sender: Any?) {
        onPaste()
    }

    // MARK: Shortcuts iPadOS would take

    struct PassThrough {
        let input: String
        let flags: UIKeyModifierFlags
        let keyCode: UInt16

        init(_ input: String, _ flags: UIKeyModifierFlags, _ keyCode: UInt16) {
            self.input = input
            self.flags = flags
            self.keyCode = keyCode
        }
    }

    private static let passThrough = [
        PassThrough("\t", .command, MacKeyCode.tab), PassThrough("\t", [.command, .shift], MacKeyCode.tab),
        PassThrough(" ", .command, MacKeyCode.space), PassThrough("`", .command, 0x32),
        PassThrough("h", .command, 0x04), PassThrough("q", .command, 0x0C), PassThrough("w", .command, 0x0D),
        PassThrough("m", .command, 0x2E),
        PassThrough(UIKeyCommand.inputLeftArrow, .control, 0x7B), PassThrough(UIKeyCommand.inputRightArrow, .control, 0x7C),
        PassThrough(UIKeyCommand.inputDownArrow, .control, 0x7D), PassThrough(UIKeyCommand.inputUpArrow, .control, 0x7E)
    ]

    override var keyCommands: [UIKeyCommand]? {
        guard isInteractive else { return nil }
        return Self.passThrough.map { shortcut in
            let command = UIKeyCommand(input: shortcut.input, modifierFlags: shortcut.flags, action: #selector(passThroughCommand(_:)))
            command.wantsPriorityOverSystemBehavior = true
            return command
        }
    }

    private static func passThroughCommand(for key: UIKey) -> UInt16? {
        let flags = key.modifierFlags.intersection([.command, .control, .alternate, .shift])
        let input = key.charactersIgnoringModifiers.lowercased()
        return passThrough.first { $0.flags == flags && $0.input == input }?.keyCode
    }

    /// Modifiers are already down on the Mac from their own presses; this sends the key itself.
    @objc private func passThroughCommand(_ command: UIKeyCommand) {
        guard let match = Self.passThrough.first(where: { $0.input == command.input && $0.flags == command.modifierFlags }) else { return }
        let modifiers = Self.modifiers(command.modifierFlags)
        send(.key(keyCode: match.keyCode, isDown: true, modifiers: modifiers))
        send(.key(keyCode: match.keyCode, isDown: false, modifiers: modifiers))
    }

    static func modifiers(_ flags: UIKeyModifierFlags) -> InputEvent.Modifiers {
        var modifiers: InputEvent.Modifiers = []
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if flags.contains(.alternate) { modifiers.insert(.option) }
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.alphaShift) { modifiers.insert(.capsLock) }
        return modifiers
    }

    // MARK: On-screen keyboard

    func setSoftKeyboardVisible(_ visible: Bool) {
        guard visible != showsSoftKeyboard else { return }
        showsSoftKeyboard = visible
        reloadInputViews()
        if visible { becomeFirstResponder() }
    }

    /// An empty input view keeps the first responder (for hardware keys) without the on-screen keyboard.
    override var inputView: UIView? { showsSoftKeyboard ? nil : UIView() }

    var hasText: Bool { true }

    func insertText(_ text: String) {
        if text == "\n" {
            send(.key(keyCode: 0x24, isDown: true, modifiers: []))
            send(.key(keyCode: 0x24, isDown: false, modifiers: []))
        } else {
            send(.text(text))
        }
    }

    func deleteBackward() {
        send(.key(keyCode: 0x33, isDown: true, modifiers: []))
        send(.key(keyCode: 0x33, isDown: false, modifiers: []))
    }

    var autocorrectionType: UITextAutocorrectionType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .none
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var keyboardType: UIKeyboardType = .asciiCapable
}
#endif
