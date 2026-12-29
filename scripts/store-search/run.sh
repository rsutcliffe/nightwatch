#!/bin/bash
# Reads where the app appears in App Store search on a real iPhone or iPad, by driving the App Store app there.
#
#   scripts/store-search/run.sh "iPad Air"                       the seven tracked terms
#   scripts/store-search/run.sh "iPad Air" "nightwatch|seeing"   chosen terms, separated by |
#
# The device is a name from `xcrun devicectl list devices`. It must be unlocked and stay awake.
# Prints one JSON line per term: position counts unpaid results only; slot counts adverts too.
# STORE_DEPTH (default 50) is how many unpaid results to read before giving up on a term.
# Needs xcodegen (brew install xcodegen). Signs with the team's wildcard development profile.
set -euo pipefail
cd "$(dirname "$0")"

device="${1:?device name}"
terms="${2:-nightwatch|astrophotography|astronomy forecast|smart telescope|light pollution|stargazing|seeing}"
log="build/last-run.log"

xcodegen generate --quiet --spec project.yml
mkdir -p build
status=0
TEST_RUNNER_STORE_TERMS="$terms" \
TEST_RUNNER_STORE_APP="${STORE_APP:-Nightwatch: Clear Sky Alerts}" \
TEST_RUNNER_STORE_DEPTH="${STORE_DEPTH:-50}" \
xcodebuild test -project StoreSearch.xcodeproj -scheme StoreSearch \
  -destination "platform=iOS,name=$device" -derivedDataPath build -jobs 4 >"$log" 2>&1 || status=$?

sed -n 's/^.*STORE|//p' "$log"
if [ "$status" -ne 0 ]; then
  echo "xcodebuild failed ($status); see scripts/store-search/$log" >&2
  exit "$status"
fi
