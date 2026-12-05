#!/bin/bash
# Quit, clean, build (Release) and open macPiano.  Usage: Scripts/run.sh [--universal]
set -euo pipefail
cd "$(dirname "$0")/.."

DEST=()
for a in "$@"; do
  case "$a" in
    --universal) DEST=(-destination 'generic/platform=macOS') ;;
    *) echo "Unknown option: $a" >&2; exit 2 ;;
  esac
done

BID=com.leafcompany.macPiano
DD=build/DerivedData
START=$SECONDS

# 1. Quit the running app (polite quit, then pkill as fallback)
if pgrep -x macPiano >/dev/null; then
  osascript -e "tell application id \"$BID\" to quit" >/dev/null 2>&1 || true
  for _ in $(seq 1 50); do pgrep -x macPiano >/dev/null || break; sleep 0.1; done
  pgrep -x macPiano >/dev/null && { pkill -x macPiano || true; sleep 0.5; }
fi

# 2. Build into a fresh DerivedData; old output is removed only once the build succeeds
rm -rf "$DD"
LOG=$(mktemp -t macPiano-build)
if ! xcodebuild -project macPiano.xcodeproj -scheme macPiano -configuration Release \
     -derivedDataPath "$DD" ${DEST[@]+"${DEST[@]}"} -quiet build >"$LOG" 2>&1; then
  grep -E "error:|warning:|BUILD FAILED" "$LOG" | sort -u || true
  echo "Build FAILED (log: $LOG). Previous build/macPiano.app left untouched." >&2
  exit 1
fi
grep -E "warning:" "$LOG" | sort -u || true

# 3. Replace build/macPiano.app with the new product
APP="$DD/Build/Products/Release/macPiano.app"
[ -d "$APP" ] || { echo "Built app not found at $APP" >&2; exit 1; }
rm -rf build/macPiano.app
ditto "$APP" build/macPiano.app

V=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" build/macPiano.app/Contents/Info.plist)
B=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" build/macPiano.app/Contents/Info.plist)
echo "macPiano $V ($B) built in $((SECONDS-START))s"
open build/macPiano.app
