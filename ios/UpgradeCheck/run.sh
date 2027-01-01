#!/bin/bash
# Installs an older version on a new simulator, writes in it, installs a newer one over the top, opens it a few
# times, and compares everything the phone kept. Usage: run.sh <older commit> <newer commit>
set -euo pipefail

older=$1
newer=$2
bundle=com.asheesh8.tradejournal
repository=$(git rev-parse --show-toplevel)
work=$(mktemp -d)

# The trading day changes at 6:00 PM in New York. The older version has to write on the same day the newer one reads.
while [ "$(TZ=America/New_York date +%H)" = 17 ]; do
  echo "Waiting for the next trading day"
  sleep 60
done

phone=$(xcrun simctl create "Pit upgrade" "iPhone 17")
xcrun simctl boot "$phone"
xcrun simctl bootstatus "$phone" -b >/dev/null

for version in older newer; do
  git -C "$repository" worktree add "$work/$version" "${!version}"
  cp "$repository/ios/ThePitUITests/UpgradeTests.swift" "$work/$version/ios/ThePitUITests/"
done

run_test() {
  local version=$1 name=$2
  (
    cd "$work/$version/ios"
    TEST_RUNNER_UPGRADE=1 xcodebuild test -project ThePit.xcodeproj -scheme ThePit \
      -destination "id=$phone" -derivedDataPath build CODE_SIGNING_ALLOWED=NO \
      -only-testing:"ThePitUITests/UpgradeTests/$name" 2>&1 | grep -E "error:|Test Case|TEST|AUDIT"
  )
}

keep_a_copy() {
  # The phone writes its preferences to disk a little later.
  sleep 10
  cp -R "$(xcrun simctl get_app_container "$phone" "$bundle" data)/Library" "$1"
}

check() {
  local write=$1 read=$2
  run_test older "$write"
  keep_a_copy "$work/$write-before"
  for _ in 1 2 3; do run_test newer "$read"; done
  keep_a_copy "$work/$write-after"
  python3 "$repository/ios/UpgradeCheck/compare.py" "$work/$write-before" "$work/$write-after"
}

check testWrite testRead
# Once more from an empty phone, with a whole day that was closed.
xcrun simctl uninstall "$phone" "$bundle"
check testWriteAClosedDay testReadAClosedDay
