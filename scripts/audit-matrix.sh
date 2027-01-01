#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception
#
# Runs the layout and accessibility audit (AuraLayoutAuditTests) on every simulator of the device
# matrix that exists on this Mac (ROADMAP N3). Text sizes, light and dark and landscape are inside
# the tests; this script adds the screen sizes. A simulator that is not installed is skipped and
# said so: the matrix is only as wide as what is installed.
#
# By default it runs the two screens used while building (iPhone 18 Pro, and iPhone 17e as the
# smallest). Run the whole matrix when a major component is finished and before a release.
#
# Usage: scripts/audit-matrix.sh [--all]    (from the repository root)
set -u
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
DERIVED="${TMPDIR:-/tmp}/aura-audit-dd"
DEVICES=(
  "iPhone 18 Pro"
  "iPhone 17e"          # smallest screen
)
if [ "${1:-}" = "--all" ]; then
  DEVICES=(
    "iPhone 17e"          # smallest screen
    "iPhone 17"           # 6.1 inch
    "iPhone Air"
    "iPhone 18 Pro"
    "iPhone 18 Pro Max"   # 6.9 inch
    "iPad mini"
    "iPad Air 11-inch"
    "iPad Pro 13-inch"
  )
fi
available=$(xcrun simctl list devices available)
failed=()
ran=()
for device in "${DEVICES[@]}"; do
  # The simulator's full name can carry a chip, "iPad Air 11-inch (M4)", so match the start of it
  udid=$(grep -E "^ *$device( \([^)]*\))? \([0-9A-F-]{36}\)" <<<"$available" | head -n 1 \
    | grep -oE '[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}')
  if [ -z "$udid" ]; then
    echo "SKIPPED (not installed): $device"
    continue
  fi
  echo "== $device"
  if xcodebuild test -project AuraTrack7.xcodeproj -scheme AuraTrack7 \
      -destination "platform=iOS Simulator,id=$udid" \
      -only-testing:AuraTrack7UITests/AuraLayoutAuditTests \
      -derivedDataPath "$DERIVED" CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= >"$DERIVED.log" 2>&1; then
    ran+=("$device")
  else
    failed+=("$device")
    echo "FAILED: $device (log: $DERIVED.log)"
  fi
done
echo "Passed: ${ran[*]:-none}"
echo "Failed: ${failed[*]:-none}"
[ ${#failed[@]} -eq 0 ]
