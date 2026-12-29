#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
#
# Release check for detection (docs/spec/detection.md rule 11): builds the Watch app in Release
# and fails if the monitoring marker is in the binary. Monitoring must exist in debug builds only
# until regulatory approval.
set -euo pipefail

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="${DERIVED_DATA:-/tmp/aura-detect-flag}"
MARKER="AURA_DETECTION_MONITORING_DEBUG_ONLY"

xcodebuild build -project "$ROOT/AuraTrack7.xcodeproj" -scheme AuraTrack7Watch \
  -configuration Release -destination 'generic/platform=watchOS Simulator' \
  -derivedDataPath "$DERIVED" CODE_SIGNING_ALLOWED=NO -quiet

APP="$(find "$DERIVED/Build/Products" -name 'AuraTrack7Watch.app' -type d | head -1)"
if [[ -z "$APP" ]]; then
  echo "check-detection-flag: the Watch app was not built" >&2
  exit 2
fi

if grep -R -a -q "$MARKER" "$APP"; then
  echo "check-detection-flag: FAILED: detection monitoring is in the Release Watch app" >&2
  exit 1
fi
echo "check-detection-flag: passed: no detection monitoring in the Release Watch app"
