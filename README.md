# Mirage

Use your Mac from your iPhone or iPad, smoothly and with every display, over your local network.

Mirage streams a Mac's screen to an iPhone or iPad and sends its input back, so it feels like sitting at the Mac. It's built for one person on their own home network: no accounts, no cloud, no relay servers. The full brief is in [docs/PRODUCT.md](docs/PRODUCT.md).

- **Mirage Host** (macOS): a menu bar app on the Mac being controlled. It advertises the Mac over Bonjour, shows a code when a new device pairs, captures and encodes its displays, and turns the client's input into real keyboard, mouse and trackpad events.
- **Mirage** (iOS and iPadOS): finds Macs on the network, pairs once with the code the Mac shows, shows one display or all of them, and sends keyboard, trackpad, mouse and touch input back.

## Features

- Hardware HEVC (or H.264) streaming at up to 120 fps via ScreenCaptureKit and VideoToolbox, with low-latency rate control and adaptation that drops bitrate, then resolution, before frame rate
- Every display of the Mac: switch with a three-finger swipe or Control-Option-[ / ], see all at once, or show another on a monitor attached to the iPad
- A hardware keyboard with Mac shortcuts passed through (Cmd-Tab, Cmd-Space, Cmd-Q, Ctrl-arrows), the on-screen keyboard, trackpad and mouse with right-click and scroll momentum, and touch or trackpad-style fingers with pinch to zoom
- An extra Mac display at the device's exact resolution
- Clipboard sync both ways and optional sound
- Bonjour discovery, end-to-end encryption (X25519 + ChaCha20-Poly1305) and pairing by a code only the Mac shows
- Reconnects after Wi-Fi drops and sleep, reopens the last Mac, keeps the display awake while watched, Wake-on-LAN for paired Macs, opens at login

## Download

Signed, notarized builds of Mirage Host with automatic updates will be at [houwert.dev/mirage](https://houwert.dev/mirage). The iPhone and iPad app ships through TestFlight.

## Requirements

- macOS 14+ on Apple silicon (Mirage Host), iOS / iPadOS 17+ (Mirage)
- Xcode 26+ to build (Swift tools 6.2)

## Building from source

```sh
git clone https://github.com/DouweBos/Mirage.git && cd Mirage
swift build && swift test   # MirageKit
cd app/Mirage
xcodebuild -project Mirage.xcodeproj -scheme Mirage -derivedDataPath build \
  -destination 'platform=macOS,arch=arm64' build CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=
open build/Build/Products/Debug/Mirage.app
xcodebuild -project Mirage.xcodeproj -scheme Mirage -derivedDataPath build \
  -destination 'generic/platform=iOS Simulator' build
```

`scripts/gallery.sh` renders every screen of the iPhone and iPad app to PNGs on a simulator of its own (see `CLAUDE.md`).

Or open `app/Mirage/Mirage.xcodeproj` in Xcode and run the `Mirage` scheme on My Mac (the host) or an iPhone or iPad (the client). To sign with your own team, create `app/Mirage/Config/Mirage.local.xcconfig` (gitignored) with your `DEVELOPMENT_TEAM` and a `MIRAGE_BUNDLE_ID_PREFIX` of your own. It pulls in MirageKit from `Packages/MirageKit` as a local package; the only remote dependency is [Sparkle](https://github.com/sparkle-project/Sparkle), on macOS only.

## MirageKit

MirageKit is Mirage's UI-free engine as a Swift package: the wire protocol between host and client (`WireMessage`, `MessageFramer`), pairing (`PairingCode`, `WakeOnLAN`) and the stream's adaptive quality (`StreamSettings`, `BitratePolicy`, which drops bitrate, then resolution, before frame rate). It has no dependencies and no platform frameworks, so it builds and tests on macOS without a simulator.

```swift
dependencies: [
    .package(url: "https://github.com/DouweBos/Mirage.git", from: "0.1.0"),
],
targets: [
    .target(name: "MyApp", dependencies: [.product(name: "MirageKit", package: "Mirage")]),
]
```

The root `Package.swift` exposes the product; the sources live in `Packages/MirageKit`. Build and test it with `swift build && swift test` from the repository root.

## Architecture

### Directory Structure

```
app/Mirage/Mirage/
├── Commands/        # MirageAction and the client's Display menu
├── Components/      # Mirage-specific reusable views (DisplayRow)
├── DesignSystem/    # Theme tokens, cards, banners, empty states
├── Bridging/        # CGVirtualDisplay declarations (macOS only)
├── Domain/          # Service protocols and live implementations
│   ├── HostServicesProtocol    # Every protocol the ViewModels depend on
│   ├── Network/     # FramedConnection (TCP + sealed frames), identity and trust stores, clipboard
│   ├── Host/        # macOS: HostServer and HostSession, capture, encoder, input, audio, virtual display
│   ├── Client/      # Bonjour browser, LiveHostConnection, video renderer and router, audio player
│   └── SystemDisplayProvider   # The Mac's displays (CoreGraphics, macOS only)
├── Models/          # App-only value types
├── Mocks/           # Mock services and fixtures for previews, tests and -MirageMockHost
├── Views/
│   ├── Host/        # Mirage Host: menu bar scenes, status, pairing, permissions (macOS)
│   ├── Client/      # The client: host list, pairing, display stage, external display
│   │   └── Stream/  # StreamView: the stream's layer and every kind of input (iOS)
│   └── Settings/    # Settings and preferences
├── Updates/         # Sparkle (macOS only)
└── Utilities/       # Launch options
```

### Key Patterns

- **One multiplatform target**: macOS builds Mirage Host, iOS and iPadOS the client. Platform splits sit behind `#if os(...)` at the edges only.
- **MirageKit**: the protocol, pairing and bitrate logic live in `Packages/MirageKit` (see above).
- **Protocol-driven**: ViewModels depend on `HostServerProtocol`, `HostPermissionsProtocol`, `DisplayProviderProtocol`, `HostBrowserProtocol`, `HostConnectionProtocol` and `ClipboardProtocol`, with `Mock*` implementations for previews and tests.
- **Media off the main actor**: video and audio go from the network queue straight to the encoder, the `VideoRouter` and the audio player; only control messages reach the main actor.
- **Observable ViewModels**: `HostViewModel` and `ClientViewModel` are `@MainActor @Observable`, injected with `.environment()`.
- **Streams in, functions out**: services report through `AsyncStream`s; views change state only through ViewModel functions and `handle(_:)`.

### Data Flow

```
Mac:     SCStream → StreamPipeline → VideoEncoder → VideoPacket ┐
                                                                  ├ FramedConnection (TCP, ChaCha20-Poly1305)
iPhone:  StreamView input → ClientViewModel → .input(InputEvent) ┘
Mac:     HostSession → InputInjector (CGEvent)
iPhone:  LiveHostConnection → VideoRouter → VideoRenderer (AVSampleBufferDisplayLayer)
Control: HostServer / LiveHostConnection → AsyncStream → ViewModels → Views
```

## License

Copyright (c) 2026 Douwe Bos.
