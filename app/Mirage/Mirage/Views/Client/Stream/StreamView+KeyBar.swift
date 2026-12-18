// Views/Client/Stream/StreamView+KeyBar.swift
// Mirage
//
// The key bar above the on-screen keyboard: Esc, Tab, latched modifiers and arrows for terminals and editors.

#if os(iOS)
import SwiftUI
import UIKit

extension StreamView {
    override var inputAccessoryView: UIView? {
        showsSoftKeyboard ? keyBarView : nil
    }

    private var keyBarView: UIView {
        if let keyBarController { return keyBarController.view }
        let controller = UIHostingController(rootView: KeyBar(state: keyBar) { [weak self] key in self?.pressBarKey(key) })
        controller.sizingOptions = .intrinsicContentSize
        controller.view.backgroundColor = .clear
        controller.view.autoresizingMask = .flexibleWidth
        controller.view.frame.size.height = 44
        keyBarController = controller
        return controller.view
    }

    private func pressBarKey(_ key: KeyBarKey) {
        tap(key.keyCode, keyBar.take())
    }
}
#endif
