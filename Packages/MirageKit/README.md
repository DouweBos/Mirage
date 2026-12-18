# MirageKit

Mirage's UI-free engine: the wire protocol between host and client (`WireMessage`, `MessageFramer`), pairing
(`PairingCode`, `WakeOnLAN`) and the stream's adaptive quality (`StreamSettings`, `BitratePolicy`).
No SwiftUI, AppKit, UIKit or other platform frameworks, so it builds and tests on macOS without a simulator.

```sh
swift build && swift test   # from the repository root
```
