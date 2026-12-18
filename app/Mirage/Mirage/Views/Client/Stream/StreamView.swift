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
    var offset: CGPoint
    var anchor: CGPoint
}

final class StreamView: UIView, UIKeyInput {
    let renderer = VideoRenderer()
    var displayID: UInt32 = 0
    var send: (InputEvent) -> Void = { _ in }
    /// Three-finger swipes switch displays: +1 next, -1 previous.
    var switchDisplay: (Int) -> Void = { _ in }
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

    // Shared with the gesture handlers.
    var zoomScale: CGFloat = 1
    var zoomOffset = CGPoint.zero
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
        backgroundColor = .black
        layer.addSublayer(renderer.layer)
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
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        renderer.layer.frame = CGRect(x: zoomOffset.x, y: zoomOffset.y, width: bounds.width * zoomScale, height: bounds.height * zoomScale)
        renderer.layer.sublayers?.forEach { $0.frame = renderer.layer.bounds }
        CATransaction.commit()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, isInteractive, takesFocus { becomeFirstResponder() }
    }

    // MARK: Coordinates

    /// Where the picture sits in the unzoomed view.
    var contentRect: CGRect {
        AVMakeRect(aspectRatio: CGSize(width: contentAspect, height: 1), insideRect: bounds)
    }

    /// A view point as a position on the Mac's display, clamped to its edges.
    func normalized(_ point: CGPoint) -> CGPoint {
        let unzoomed = CGPoint(x: (point.x - zoomOffset.x) / zoomScale, y: (point.y - zoomOffset.y) / zoomScale)
        let rect = contentRect
        guard rect.width > 0, rect.height > 0 else { return CGPoint(x: 0.5, y: 0.5) }
        return CGPoint(x: min(max((unzoomed.x - rect.minX) / rect.width, 0), 1), y: min(max((unzoomed.y - rect.minY) / rect.height, 0), 1))
    }

    /// A display position as a point in the view, for following the pointer while zoomed.
    func viewPoint(_ normalized: CGPoint) -> CGPoint {
        let rect = contentRect
        return CGPoint(x: (rect.minX + normalized.x * rect.width) * zoomScale + zoomOffset.x,
                       y: (rect.minY + normalized.y * rect.height) * zoomScale + zoomOffset.y)
    }

    func movePointer(to normalized: CGPoint) {
        pointer = normalized
        send(.pointerMove(display: displayID, x: normalized.x, y: normalized.y))
    }

    func click(_ button: InputEvent.MouseButton, at normalized: CGPoint) {
        movePointer(to: normalized)
        send(.button(button, isDown: true, display: displayID, x: normalized.x, y: normalized.y))
        send(.button(button, isDown: false, display: displayID, x: normalized.x, y: normalized.y))
    }

    // MARK: Hardware keyboard

    override var canBecomeFirstResponder: Bool { isInteractive }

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
        if Self.passThroughCommand(for: key) != nil { return true }
        if isDown { heldKeys.insert(code) } else { heldKeys.remove(code) }
        send(.key(keyCode: code, isDown: isDown, modifiers: Self.modifiers(key.modifierFlags)))
        return true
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
