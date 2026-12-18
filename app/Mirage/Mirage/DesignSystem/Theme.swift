// DesignSystem/Theme.swift
// Mirage
//
// Every color the UI uses. Values live in the asset catalog with light and dark variants.

import SwiftUI

enum Theme {
    static let background = Color(.background)
    static let surface = Color(.surface)
    static let surfaceRaised = Color(.surfaceRaised)
    static let border = Color(.border)
    static let textPrimary = Color(.textPrimary)
    static let textSecondary = Color(.textSecondary)
    /// The asset itself, not `Color.accentColor`, which on macOS follows the system accent.
    static let accent = Color(.accent)
    static let success = Color(.success)
    static let warning = Color(.warning)
    static let danger = Color(.danger)
    static let info = Color(.info)
    /// Text and symbols on an accent fill.
    static let onAccent = Color(.onAccent)
    /// The backdrop's gradient: saturated enough in light mode that glass has color to bend.
    static let glowPrimary = Color(.glowPrimary)
    static let glowSecondary = Color(.glowSecondary)
    static let glowTertiary = Color(.glowTertiary)

    static let selectionFill = accent.opacity(0.16)
    static let subtleFill = textSecondary.opacity(0.12)
    static let warningFill = warning.opacity(0.14)
    static let dangerFill = danger.opacity(0.12)
    static let successFill = success.opacity(0.12)

    enum Radius {
        static let card: CGFloat = 14
        static let tile: CGFloat = 6
        static let pill: CGFloat = 20
        static let row: CGFloat = 10
        /// Floating glass cards and panels.
        static let glass: CGFloat = 26
    }

    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 12
        static let lg: CGFloat = 16
        static let xl: CGFloat = 24
    }
}

extension Font {
    static let pageTitle = Font.system(size: 22, weight: .semibold, design: .rounded)
    static let cardTitle = Font.system(size: 17, weight: .semibold, design: .rounded)
    static let rowTitle = Font.system(size: 13, weight: .medium)
    static let sectionLabel = Font.system(size: 12, weight: .semibold)
    /// Tabular digits rather than a code font: numbers line up without looking like a terminal.
    static let monoCaption = Font.system(size: 12, weight: .medium).monospacedDigit()
    static let pairingCode = Font.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit()
    static let heroTitle = Font.system(size: 28, weight: .bold, design: .rounded)
}
