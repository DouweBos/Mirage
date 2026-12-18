#!/usr/bin/env bash
# The iOS app's component gallery: builds the Debug app, renders the stories in app/Mirage/Mirage/Gallery/ to PNGs
# on a simulator of its own (never one you're using), in dark and light, and prints one path per line.
#
#   scripts/gallery.sh [filter] [--device ipad|iphone|both|"<simulator device type>"] [--theme dark|light]
#                      [--out <dir>] [--no-build] [--browse]
#
# filter matches story ids by substring (e.g. "stage", "hosts/list"). --browse leaves the simulator up with the
# gallery as a tappable list instead of rendering.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP_DIR="$ROOT/app/Mirage"
APP="$APP_DIR/build/Build/Products/Debug-iphonesimulator/Mirage.app"
BUNDLE_ID="dev.houwert.mirage"
TAG="$(printf '%s' "$ROOT" | shasum | cut -c1-6)"

filter=""; devices="ipad"; themes="dark,light"; out=""; build=1; browse=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --device) devices="$2"; shift 2 ;;
        --theme) themes="$2"; shift 2 ;;
        --out) out="$2"; shift 2 ;;
        --no-build) build=0; shift ;;
        --browse) browse=1; shift ;;
        --*) echo "unknown option $1" >&2; exit 2 ;;
        *) filter="$1"; shift ;;
    esac
done

case "$devices" in
    ipad) devices=("iPad Pro 11-inch (M5)") ;;
    iphone) devices=("iPhone 17") ;;
    both) devices=("iPad Pro 11-inch (M5)" "iPhone 17") ;;
    *) devices=("$devices") ;;
esac

if [[ $build == 1 ]]; then
    # Signed ad hoc: an unsigned simulator app has no Keychain.
    if ! log=$(xcodebuild -project "$APP_DIR/Mirage.xcodeproj" -scheme Mirage -configuration Debug \
        -destination 'generic/platform=iOS Simulator' -derivedDataPath "$APP_DIR/build" build -quiet \
        CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= 2>&1); then
        grep "error:" <<<"$log" >&2 || tail -30 <<<"$log" >&2
        exit 1
    fi
fi
[[ -d "$APP" ]] || { echo "no gallery build yet — drop --no-build" >&2; exit 1; }

# This checkout's simulator for the device type, created on first use and kept for the next run.
simulator() {
    local type="$1" slug name udid
    slug="$(tr '[:upper:]' '[:lower:]' <<<"$type" | tr -cs 'a-z0-9' '-' | sed 's/-$//')"
    name="mirage-gallery-$slug-$TAG"
    udid="$(xcrun simctl list devices available -j | /usr/bin/python3 -c '
import json, sys
name = sys.argv[1]
for devices in json.load(sys.stdin)["devices"].values():
    for d in devices:
        if d["name"] == name:
            print(d["udid"]); sys.exit()' "$name")"
    [[ -n "$udid" ]] || udid="$(xcrun simctl create "$name" "$type")"
    echo "$udid"
}

render() {
    local type="$1" udid dir index
    udid="$(simulator "$type")"
    xcrun simctl boot "$udid" 2>/dev/null || true
    xcrun simctl bootstatus "$udid" -b >/dev/null
    # The simulator outlives the run; the app's data shouldn't.
    xcrun simctl uninstall "$udid" "$BUNDLE_ID" 2>/dev/null || true
    xcrun simctl install "$udid" "$APP"
    if [[ $browse == 1 ]]; then
        xcrun simctl launch "$udid" "$BUNDLE_ID" -MirageGallery browse >/dev/null
        echo "browsing on simulator $udid ($type); shut it down with: xcrun simctl shutdown $udid" >&2
        return
    fi
    dir="${out:-${TMPDIR:-/tmp}/mirage-gallery-$TAG}/$(tr '[:upper:] ' '[:lower:]-' <<<"$type" | tr -cd 'a-z0-9-')"
    rm -rf "$dir" && mkdir -p "$dir"
    index="$dir/index.json"
    xcrun simctl launch "$udid" "$BUNDLE_ID" -MirageGallery render -MirageGalleryOut "$dir" \
        -MirageGalleryFilter "$filter" -MirageGalleryThemes "$themes" >/dev/null
    local deadline=$((SECONDS + 300))
    until [[ -f "$index" ]]; do
        if (( SECONDS > deadline )); then
            xcrun simctl shutdown "$udid" || true
            echo "the gallery never wrote index.json" >&2; exit 1
        fi
        sleep 0.5
    done
    sleep 0.2
    xcrun simctl shutdown "$udid" || true
    /usr/bin/python3 -c 'import json, sys; [print(e["path"]) for e in json.load(open(sys.argv[1]))]' "$index"
    [[ -s "$index" && "$(cat "$index")" != "[]" ]] || { echo "no story matches \"$filter\"" >&2; exit 1; }
}

for device in "${devices[@]}"; do render "$device"; done
