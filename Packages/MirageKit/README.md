# MirageKit

Mirage's UI-free engine: the wire protocol between host and client (`WireMessage`, `MessageFramer`), pairing
(`PairingCode`, `PasskeyProof`, `WakeOnLAN`) and the stream's adaptive quality (`StreamSettings`, `BitratePolicy`).
No SwiftUI, AppKit, UIKit or other platform frameworks, so it builds and tests on macOS without a simulator.

```sh
swift build && swift test   # from the repository root
```

## Security

Every connection starts with `ClientHandshake` / `HostHandshake`: an X25519 exchange of ephemeral and identity keys,
HKDF into one ChaCha20-Poly1305 key per direction (`SecureChannel`). Devices that don't trust each other yet then run
`ClientPairing` / `HostPairing` inside the sealed session: the Mac shows a random 6-digit code, the user types it on
the iPhone or iPad, and both prove they know it one committed digit at a time, so neither the code nor a guessable
hash of it ever crosses the network.
