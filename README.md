# Mirage

Use your Mac from your iPhone or iPad, smoothly and with every display, over your local network.

Mirage streams a Mac's screen to an iPhone or iPad and sends its input back, so it feels like sitting at the Mac. It's built for one person on their own home network: no accounts, no cloud, no relay servers. The full brief is in [docs/PRODUCT.md](docs/PRODUCT.md).

- **Mirage Host** (macOS): a menu bar app on the Mac being controlled. It advertises the Mac over Bonjour, shows the pairing code and lists the displays an iPhone or iPad can show.
- **Mirage** (iOS and iPadOS): finds Macs on the network, pairs with a 6-digit code once, and shows one display or all of them.

## Features

- Automatic discovery over Bonjour; first-time pairing with a code shown on the Mac
- Every display of the Mac, switched with a gesture or Control-Option-[ / ]
- Opens at login on the Mac
- Planned: hardware HEVC streaming at 60–120 fps with adaptive bitrate, keyboard/trackpad/touch input, virtual displays at the device's resolution, clipboard and audio, Wake-on-LAN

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
├── Domain/          # Service protocols and live implementations
│   ├── HostServicesProtocol    # Display provider, advertiser, browser, connection
│   ├── BonjourHostAdvertiser   # Makes the Mac findable (Network.framework)
│   ├── BonjourHostBrowser      # Finds Macs on the LAN
│   └── SystemDisplayProvider   # The Mac's displays (CoreGraphics, macOS only)
├── Models/          # App-only value types
├── Mocks/           # Mock services and fixtures for previews, tests and -MirageMockHost
├── Views/
│   ├── Host/        # Mirage Host: menu bar scenes, status, pairing code (macOS)
│   ├── Client/      # The iPhone and iPad client: host list, pairing, display stage
│   └── Settings/    # Settings and preferences
├── Updates/         # Sparkle (macOS only)
└── Utilities/       # Launch options
```

### Key Patterns

- **One multiplatform target**: macOS builds Mirage Host, iOS and iPadOS the client. Platform splits sit behind `#if os(...)` at the edges only.
- **MirageKit**: the protocol, pairing and bitrate logic live in `Packages/MirageKit` (see above).
- **Protocol-driven**: ViewModels depend on `HostBrowserProtocol`, `HostConnectionProtocol`, `DisplayProviderProtocol` and `HostAdvertiserProtocol`, with `Mock*` implementations for previews and tests.
- **Observable ViewModels**: `HostViewModel` and `ClientViewModel` are `@MainActor @Observable`, injected with `.environment()`.
- **Streams in, functions out**: services report through `AsyncStream`s; views change state only through ViewModel functions and `handle(_:)`.

### Data Flow

```
Mac displays / Bonjour  →  Domain services  →  AsyncStream  →  ViewModels  →  Views
                              (protocols)                     (@Observable)  (SwiftUI)
Touch/keys  →  ClientViewModel  →  HostConnection  →  WireMessage / MessageFramer  →  Mirage Host
```

## License

Copyright (c) 2026 Douwe Bos.
