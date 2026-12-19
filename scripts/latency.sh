#!/bin/bash
# Measures input-to-picture latency on this Mac with the real encoder, sealed connection and decoder, over shaped links.
#
#   scripts/latency.sh [--scenarios pointer,pause,scroll,typing] [--links local,wifi,weak-wifi,congested] [--seconds 10]
#                      [--codec hevc|h264] [--save-baseline] [--strict] [--no-build]
#
# Prints a table and compares it with benchmarks/latency-baseline.json; --strict fails on a p50 regression,
# --save-baseline makes this run the new baseline. Baselines are only comparable on the same Mac.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
scenarios="" links="" codec="" seconds="10" save=0 strict=0 action="test"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --scenarios) scenarios="$2"; shift 2 ;;
    --links) links="$2"; shift 2 ;;
    --seconds) seconds="$2"; shift 2 ;;
    --codec) codec="$2"; shift 2 ;;
    --save-baseline) save=1; shift ;;
    --strict) strict=1; shift ;;
    --no-build) action="test-without-building"; shift ;;
    -h|--help) sed -n '2,/^set /p' "$0" | sed '$d' | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Unknown option $1" >&2; exit 2 ;;
  esac
done

output="${TMPDIR:-/tmp}/mirage-latency"
baseline="$root/benchmarks/latency-baseline.json"
rm -rf "$output"
mkdir -p "$output"

cd "$root/app/Mirage"
set +e
TEST_RUNNER_MIRAGE_BENCH=1 \
TEST_RUNNER_MIRAGE_BENCH_SCENARIOS="$scenarios" \
TEST_RUNNER_MIRAGE_BENCH_LINKS="$links" \
TEST_RUNNER_MIRAGE_BENCH_SECONDS="$seconds" \
TEST_RUNNER_MIRAGE_BENCH_CODEC="$codec" \
TEST_RUNNER_MIRAGE_BENCH_OUTPUT="$output" \
TEST_RUNNER_MIRAGE_BENCH_BASELINE="$baseline" \
TEST_RUNNER_MIRAGE_BENCH_STRICT="$strict" \
xcodebuild -project Mirage.xcodeproj -scheme Mirage -derivedDataPath build -destination 'platform=macOS,arch=arm64' \
  "$action" -only-testing:MirageTests/LatencyBenchmarks > "$output/xcodebuild.log" 2>&1
status=$?
set -e

if [[ ! -f "$output/latest.txt" ]]; then
  grep -E "error:|✘|failed" "$output/xcodebuild.log" | tail -20 >&2
  echo "No results; the full log is $output/xcodebuild.log" >&2
  exit 1
fi
cat "$output/latest.txt"
if [[ $save -eq 1 ]]; then
  cp "$output/latest.json" "$baseline"
  echo "Saved as the baseline: $baseline"
fi
exit $status
