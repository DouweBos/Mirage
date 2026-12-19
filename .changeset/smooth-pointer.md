---
"mirage": patch
---

- The pointer no longer stalls and jumps while moving: a frame held back by a busy network is sent as soon as it clears, and the screen is sharpened only after a full second of stillness.
- The stream no longer shrinks and regrows on Wi-Fi that is slow to answer but not busy.
- MirageKit: `NetworkSample` takes a `baselineRoundTripMilliseconds`, and only the round trip above it counts as congestion.
