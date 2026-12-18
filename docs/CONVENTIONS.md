# Mirage — Development Conventions

This document defines the patterns, naming rules, and constraints every change
follows. Deviating from these conventions creates merge conflicts and
architectural drift.

---

## 1. Protocol-First Development

Every feature starts with the protocol, not the concrete type.

- View code and ViewModels **always** reference protocol types (`any HostBrowserProtocol`,
  `any DisplayProviderProtocol`), never concrete implementations.
- Protocols live in `Domain/HostServicesProtocol.swift` (or next to their feature in `Domain/`).
- Concrete implementations (`BonjourHostBrowser`, `SystemDisplayProvider`) live in `Domain/`;
  platform-free logic lives in the `Packages/MirageKit` local package.
- Every protocol has a `Mock*` implementation in `Mocks/` for previews and tests.

```swift
// Correct — depends on protocol
final class ClientViewModel {
    private let browser: any HostBrowserProtocol
}

// Wrong — depends on concrete type
final class ClientViewModel {
    private let browser: BonjourHostBrowser
}
```

---

## 2. Observable ViewModels

All ViewModels use the `@Observable` macro (Observation framework).
Do **not** use `ObservableObject` / `@Published`.

```swift
import Observation

@MainActor
@Observable
final class HostViewModel {
    private(set) var displays: [DisplayInfo] = []
    private(set) var pairingRequest: PairingRequest?

    func cancelPairing() {
        server.cancelPairing()
    }
}
```

- Inject ViewModels with `.environment(viewModel)` and read them with
  `@Environment(HostViewModel.self)` — not `@StateObject` or `@EnvironmentObject`.
- State is `private(set)`; views change it through ViewModel functions, never by
  writing properties. This keeps one place to add analytics later.
- Menus, shortcuts and `-MirageAction` all go through the ViewModel's `handle(_:)`.

---

## 3. MainActor Isolation

- The app target and MirageKit default to `MainActor` isolation. ViewModels are
  explicitly `@MainActor @Observable`.
- Value types that cross threads (everything in MirageKit's protocol, network
  callbacks) are `nonisolated` and `Sendable`.
- Network and display callbacks reach the ViewModels through `AsyncStream`s.
- The media path (capture, encode, send, receive, decode, audio) is `nonisolated` classes
  guarding their state with a lock, and never waits on the main actor. Control messages
  hop to the main actor at the network edge (`FramedConnection`'s handler), nowhere else.

---

## 4. Async / Await Everywhere

- Use `async throws` for all operations that touch the network, displays or disk.
- Never block the main thread; capture, encode and decode run off the main actor.
- Use structured concurrency (`async let`, `TaskGroup`) and support cancellation
  in long-running streams (`continuation.onTermination`).

---

## 5. Value Types for Data

Model types exchanged across protocol boundaries are value types (`struct` or
`enum`) and conform to `Sendable`: `DisplayInfo`, `HostEndpoint`, `InputEvent`,
`WireMessage`, `StreamSettings`. Never expose mutable reference types from
protocol methods.

---

## 6. Error Handling

Define domain-specific error types that conform to `LocalizedError`, with a
message a user can act on:

```swift
public enum MirageError: LocalizedError {
    case pairingRejected
    case hostUnreachable(name: String)

    public var errorDescription: String? {
        switch self {
        case .pairingRejected: "That code doesn't match the one on the Mac."
        case let .hostUnreachable(name): "Couldn't reach \(name)."
        }
    }
}
```

Propagate errors upwards to ViewModels. ViewModels catch and expose
`errorMessage: String?` for the UI.

---

## 7. SwiftUI Patterns

### View Structure

Keep views thin. Logic belongs in ViewModels.

```swift
struct HostListView: View {
    @Environment(ClientViewModel.self) private var client

    var body: some View {
        // Layout and bindings only.
    }
}
```

### Previews

Every view and design-system component has a `#Preview` that injects mocks
(`ClientViewModel.mock()`, `HostViewModel.mock()`, `MockData`).

### Design system

- All colors come from `Theme` (asset-catalog tokens, light and dark). No
  `Color.red`, `Color(red:)`, hex or platform colors in views.
- Content sits in cards (`.card()`, or `.panel()` for edge-to-edge lists) on
  `Theme.background`.
- SF Symbols only, no emoji.
- Reusable components live in `DesignSystem/` (tokens and primitives) or
  `Components/` (Mirage-specific). Check both before building a one-off.
- Toolbar items stay inside `.toolbar {}`.

### State Ownership

| State type | Owned by |
|---|---|
| Transient UI state (focus, sheet visibility) | `@State` in the view |
| Shared domain state | ViewModel (`@Observable`) |
| Persisted preferences | `@AppStorage` / `UserDefaults` keys in `MiragePreferences` |

---

## 8. Naming Conventions

| Category | Convention | Example |
|---|---|---|
| Protocols | `*Protocol` suffix | `HostBrowserProtocol` |
| ViewModels | `*ViewModel` suffix | `ClientViewModel` |
| Views | Descriptive noun phrase | `DisplayStageView` |
| Mocks | `Mock*` prefix | `MockHostConnection` |
| Value types | Plain noun | `DisplayInfo`, `HostEndpoint` |
| Actions / commands | Verb phrase | `MirageAction.nextDisplay` |
| Errors | Plain enum | `MirageError`, `ClientError` |

File names match the primary type they declare (one type per file for
protocols and ViewModels; views may group closely related small views).
Files stay under 500 lines and views under 300; split when approaching that.

---

## 9. Directory Layout and MirageKit

| Directory | Holds |
|---|---|
| `Packages/MirageKit/` | Wire protocol, framing, pairing, bitrate policy. No SwiftUI, AppKit, UIKit or platform frameworks, no `#if os()` |
| `Commands/` | `MirageAction` and menu commands |
| `Components/` | Mirage-specific reusable views |
| `DesignSystem/` | `Theme` and primitives |
| `Domain/` | Service protocols and their live implementations |
| `Models/` | App-only value types |
| `Mocks/` | Mock services and fixtures |
| `Views/Host/` | Mirage Host (macOS) |
| `Views/Client/` | The iPhone and iPad client |
| `Views/Settings/` | Settings and `MiragePreferences` |
| `Updates/` | Sparkle (macOS only) |
| `Utilities/` | Launch options and helpers |

MirageKit's own `Package.swift` and the root one keep the same targets and
settings. `swift build && swift test` from the repository root must stay green.

---

## 10. Xcode Project — Folder References

The Xcode project uses `PBXFileSystemSynchronizedRootGroup` (Xcode 16
folder references). Any `.swift` file added inside `app/Mirage/Mirage/` is
automatically compiled without touching `project.pbxproj`.

This is the primary mechanism for keeping parallel branches merge-conflict-free.
Never revert to explicit file references.

---

## 11. Keyboard Shortcuts and Menu Commands

Menu commands live in `Commands/` and dispatch `MirageAction`s through the
ViewModels' `handle(_:)`. The client's shortcuts use Control-Option so the Mac
shortcuts the stream passes through (Cmd-Tab, Cmd-Space, Ctrl-arrows) stay free.

---

## 12. Platforms

- One multiplatform target: macOS 14 (Mirage Host) and iOS / iPadOS 17 (the client, iPhone and iPad). Client views adapt to compact width.
- Platform differences go behind `#if os(macOS)` / `#if os(iOS)` at the smallest
  scope, and only at the edges: the app shell, commands and menus, Sparkle,
  platform services (`SystemDisplayProvider`, login items) and platform views.
- Domain protocols, ViewModels, the design system and MirageKit stay platform-neutral.
- Sparkle is macOS only; iPhone and iPad builds ship through TestFlight.
- No platform colors in views; hardened runtime and no sandbox are macOS-only settings.

---

## 13. Testing

- App tests live in `MirageTests/` (Swift Testing), MirageKit tests in
  `Packages/MirageKit/Tests`.
- Use mocks for all ViewModel tests and a throwaway `UserDefaults(suiteName:)`
  for anything persisted.
- UI tests live in `MirageUITests/` and run only on request; they take over the screen.
- Never pair with, stream from or send input to a real Mac in tests.
