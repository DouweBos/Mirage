# Mirage — product brief

**Use your Mac from your iPhone or iPad, smoothly and with every display, over your local network.**

## What it is
Mirage streams a Mac's screen to an iPhone or iPad and sends its input back, so it feels like sitting at the Mac. It's built for one person on their own home network: no accounts, no cloud, no relay servers.

## Platforms
- **Mirage Host** (macOS 14+, Apple silicon): a menu bar app on the Mac being controlled.
- **Mirage** (iOS 17+ / iPadOS 17+): the client app on iPhone and iPad.

## Core features
1. **Smooth streaming**
   - 60 fps by default; 120 fps on ProMotion iPads when the network allows.
   - Under 30 ms from input to what you see, on a normal LAN.
   - Hardware HEVC/H.264 encoding on the Mac (ScreenCaptureKit + VideoToolbox) and hardware decoding on the iPad.
   - Bitrate adapts to Wi-Fi conditions automatically and drops resolution before frame rate.
2. **Multiple monitors**
   - Lists all of the Mac's displays.
   - Switch displays with a gesture or a shortcut, or see them all at once.
   - Can open a second display on an external monitor connected to the iPad.
3. **Native Mac-like input**
   - Magic Keyboard / trackpad / mouse with real pointer, scroll momentum and right-click.
   - Mac shortcuts pass through (Cmd-Tab, Cmd-Space, Cmd-Q, Ctrl-arrows).
   - Touch mode for when there's no keyboard: tap to click, two-finger scroll, pinch to zoom.
4. **Matches the iPad's screen**
   - Optionally creates a virtual display on the Mac at the iPad's exact resolution and aspect ratio, so there are no black bars and nothing is scaled.
5. **Clipboard and audio**
   - Clipboard syncs both ways.
   - Optionally streams the Mac's audio to the iPad.
6. **Zero-config pairing**
   - The Mac is found automatically on the LAN via Bonjour.
   - First-time pairing with a 6-digit code shown on the Mac; the devices are trusted after that.
   - All traffic is end-to-end encrypted.
7. **Reliability**
   - The host starts at login and survives sleep, wake and network changes.
   - It reconnects automatically within seconds.
   - Optionally wakes the Mac over the network (Wake-on-LAN).

## Non-goals (v1)
Connecting over the internet, Windows or Linux hosts, more than one viewer at once, file transfer, recording, and accounts or sign-in.

## Success criteria
- On a 5 GHz network, using it feels like working on a local Mac: no noticeable lag when typing or scrolling, and steady frames while dragging windows.
- From opening the app on iPhone or iPad to controlling the Mac takes under 3 seconds.
- It runs for weeks without manual restarts.
