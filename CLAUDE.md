# Mirage

Use your Mac from your iPhone or iPad over the local network. One SwiftUI app target: on macOS it is **Mirage Host**, a menu bar app that advertises the Mac over Bonjour, pairs new devices with a code it shows, captures and encodes its displays and injects the client's input; on iOS and iPadOS it is the **Mirage** client that finds Macs, pairs once, shows their displays and sends input back. The product brief is `docs/PRODUCT.md`.

## Repo layout

```
Package.swift                 # exposes MirageKit to other apps; keep in step with Packages/MirageKit/Package.swift
Packages/MirageKit/           # UI-free engine: wire protocol, framing, pairing, bitrate policy
app/Mirage/Mirage.xcodeproj   # one multiplatform target + MirageTests + MirageUITests, shared scheme committed
app/Mirage/Mirage/            # app sources (folder-synchronized: new files compile without pbxproj edits)
app/Mirage/Config/Mirage.xcconfig   # team, bundle id prefix; override in a gitignored Mirage.local.xcconfig
app/Mirage/.swiftlint.yml
scripts/render-icon.swift     # renders AppIcon.icon
fastlane/, Gemfile, .github/workflows/release.yml, .changeset/
docs/CONVENTIONS.md, docs/PRODUCT.md
```

## Development Guidelines

- This is not a production app. Never plan or implement data migrations — just refactor directly.
- Prefer functions on ViewModels over writing to properties directly. This makes adding analytics easier later.
- ViewModels use `@Observable` and `@MainActor`. `HostViewModel` (macOS) and `ClientViewModel` (iPhone and iPad) own their state; menus, shortcuts and `-MirageAction` go through their `handle(_:)`.
- Views and ViewModels depend on the protocols in `Domain/HostServicesProtocol.swift`, never on `Bonjour*` or `SystemDisplayProvider`; each has a `Mock*` in `Mocks/`.
- Never move toolbar items out of `.toolbar {}` into the view hierarchy.
- One multiplatform target (macOS 14, iOS / iPadOS 17, iPhone and iPad). Keep platform splits in `#if os(...)` at the smallest scope, only at the edges (app shell, commands, Sparkle, platform services and views). Domain protocols, ViewModels, the design system and MirageKit stay platform-neutral. Sparkle is macOS only.
- How to verify: after any Swift change, also run the iOS simulator build below; SwiftLint and the macOS build miss iOS-only breakage. Always pass `-derivedDataPath build`: it is worktree-local and goes away with the worktree.

## MirageKit

`Packages/MirageKit` is the UI-free engine: `WireMessage` and `MessageFramer` (the protocol between host and client), `PairingCode` and `WakeOnLAN`, `StreamSettings` and `BitratePolicy`. The root `Package.swift` exposes it as the `MirageKit` product.

- No SwiftUI, AppKit, UIKit or other platform frameworks, and no `#if os()`. It must build and test on macOS without a simulator.
- Value types are `nonisolated` and `Sendable`: they cross the network queues.
- Keep `swift build && swift test` at the repository root green, along with the app's build and tests.
- MirageKit's `Package.swift` and the root one must keep the same targets and settings.
- Fix bugs found through the app in MirageKit itself, not around it in the app.
- Breaking API changes need a `minor` bump, with a note for other apps in the changeset.

## Design system

1. All colors come from `Theme` (asset catalog tokens, light and dark). No `Color.red`, `Color(red:)`, hex or platform colors in views.
2. Content sits in cards (`.card()`, or `.panel()` for edge-to-edge lists) on `Theme.background`.
3. SF Symbols only, no emoji. Codes, resolutions and rates use `.monoCaption` (the pairing code `.pairingCode`).
4. Reusable components live in `DesignSystem/` (tokens and primitives) or `Components/` (Mirage-specific), each with a `#Preview`. Check both before building a one-off.

## Build and test

```sh
swift build && swift test   # MirageKit, from the repository root
cd app/Mirage
xcodebuild -project Mirage.xcodeproj -scheme Mirage -derivedDataPath build -destination 'platform=macOS,arch=arm64' build
xcodebuild -project Mirage.xcodeproj -scheme Mirage -derivedDataPath build -destination 'platform=macOS,arch=arm64' test -only-testing:MirageTests
xcodebuild -project Mirage.xcodeproj -scheme Mirage -derivedDataPath build -destination 'generic/platform=iOS Simulator' build
```

Launch the Mac build with `open -n build/Build/Products/Debug/Mirage.app`. Lint with `swiftlint` from `app/Mirage`. UI tests run only on request; they take over the screen. For local builds without a paid account, append `CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=`.

Dev launch flags: `-MirageMockHost YES` runs on fixtures with no network (the host shows two displays and a pairing request with code `123 456`; the client finds two Macs and accepts that code). `-MirageHostWindow YES` (macOS) shows the menu bar item's content in a window, since the menu bar window can't be opened from a script. `-MirageAction <MirageAction rawValue>` runs an action once started (e.g. `connectFirstHost`, `nextDisplay`, `cancelPairing`). `-MirageAppearance dark|light` forces an appearance. `-MirageTestPattern YES` (macOS) streams moving color bars instead of the screen, so no Screen Recording permission is needed. `-MirageDryRunInput YES` (macOS) logs input instead of posting it. `-MiragePairingCode 123456` fixes the host's code and makes the client submit it by itself.

End to end on this Mac: launch the host with `-MirageTestPattern YES -MirageDryRunInput YES -MiragePairingCode 123456`, then the client in a simulator you booted yourself with `-MirageAction connectFirstHost -MiragePairingCode 123456`. Build the simulator app signed (`CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=`), not with `CODE_SIGNING_ALLOWED=NO`; unsigned builds have no Keychain.

## Latency

`scripts/latency.sh [--scenarios pointer,pause,scroll,typing] [--links local,wifi,weak-wifi,congested] [--seconds 10] [--codec hevc|h264] [--save-baseline] [--strict]` measures input-to-picture latency on this Mac, no devices needed: a client sends input over the real sealed connection, the host draws it on a synthetic text-heavy screen (`MirageTests/Latency/BenchScreen.swift`) and streams it with the real `DisplayStream`, encoder and bitrate policy, through a relay that shapes the link like Wi-Fi, and the client decodes it with VideoToolbox. It prints p50/p95/p99 per scenario and link, split into uplink, capture wait, encode, send and decode, next to `benchmarks/latency-baseline.json`.

- Optimize against the p50s; p95 moves a few ms between runs. `--strict` fails when a p50 gets more than 10% and 1.5 ms worse.
- A change to the stream, encoder, framing or bitrate policy runs it before and after, and saves a new baseline with `--save-baseline` when it gets faster. Baselines only compare on the same Mac.
- The numbers stop at the decoded frame; a device's display adds up to one refresh on top.

## Gallery (iOS)

`scripts/gallery.sh [filter] [--device ipad|iphone|both|"<device type>"] [--theme dark|light] [--no-build] [--browse]` renders the client's stories (`app/Mirage/Mirage/Gallery/Stories/`) to PNGs, dark and light, on a simulator of its own per checkout (default iPad Pro 11-inch (M5)), and prints one path per line; `--browse` leaves the gallery up as a tappable list. Read the PNGs to review a design: compiling is not a design review.

- Every screen state and component has a story: the host list (searching with setup steps, first run), pairing, connecting and reconnecting, the stage (one display, immersive, two displays side by side and stacked, an ultrawide fitted and zoomed to fill, all displays, notice, waiting for video), the external display, Settings, and `design/theme` (every token and type style).
- Stories run on the mocks and drive the real `ClientViewModel` into a state through its functions (`configure` sets the mocks, `setup` acts); no state is faked in the views. Streams show a still Mac desktop (`GalleryDesktop`) instead of video.
- A UI change adds or updates its story and runs `scripts/gallery.sh <id> --device both` before it's done, looking at both themes.
- Landscape stories rotate on iPhone; windowed iPadOS refuses programmatic rotation, so on iPad they render in a landscape-sized window of their own.

Never pair with, stream from or send input to a real Mac other than the one you're on while testing; use `-MirageMockHost YES`.

Releases: run the Release workflow on `main` with a `beta` or `production` channel. Two legs build in parallel with one version and build number: `fastlane mac release` signs, notarizes and appends Mirage Host to the Sparkle appcast served through houwert.dev/mirage/updates; `fastlane ios testflight` uploads the iPhone and iPad app to TestFlight. Once both pass, `fastlane mac publish` tags, writes the changelog (production) and creates the GitHub release.

## Conventions

- Files under 500 lines, views under 300; split when approaching that.
- Commit when a thing is done. Every feature, fix or refactor gets its own commit the moment it works, with its tests and docs, so each one stands alone and is revertable. If several unrelated changes have piled up in the tree, split them by hunk rather than committing one lump. Committing is not pushing: push only when asked.
- Commit messages: Conventional Commits, `type(scope): subject`, one short lowercase subject.
- Comments explain why, in 1–2 lines, describing the code as it stands.
- User-facing changes add a changeset: `.changeset/<name>.md` with front matter `"mirage": minor` (new features) or `"mirage": patch` (fixes), and a short note for users (a `- ` list for several). These become the release notes and set the version bump. Never write `major`: Mirage stays 0.x until 1.0 is a deliberate decision, and the release lane rejects it.
- See `docs/CONVENTIONS.md` for protocols, naming and testing.
