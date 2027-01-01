#!/bin/bash
# Opens two browser pages that wait for a call from the iPhone simulator: one whose id comes before the phone's, one after.
# Needs node, and Chrome at $CHROME. Logs go to $LOGS.
set -euo pipefail
cd "$(dirname "$0")"
logs="${LOGS:-$(mktemp -d)}"
mkdir -p "$logs"
(cd ../.. && [ -d node_modules/react ] || npm ci --ignore-scripts --no-audit --no-fund >"$logs/npm.log" 2>&1)
npx --yes esbuild@0.25.12 page.jsx --bundle --jsx=automatic --define:process.env.NODE_ENV='"production"' --outfile="$logs/page.js" --log-level=warning
nohup node relay.mjs "$logs/page.js" >"$logs/relay.log" 2>&1 &
for _ in $(seq 50); do curl -sf localhost:8797 >/dev/null && break; sleep 0.2; done
chrome="${CHROME:-/Applications/Google Chrome.app/Contents/MacOS/Google Chrome}"
for room in first last; do
  me=$([ $room = first ] && echo 00000000-0000-4000-8000-000000000001 || echo ffffffff-0000-4000-8000-000000000001)
  nohup "$chrome" --headless=new --no-sandbox --no-first-run --user-data-dir="$logs/$room" --use-fake-device-for-media-stream --use-fake-ui-for-media-stream \
    --autoplay-policy=no-user-gesture-required "http://localhost:8797/?room=$room&me=$me" >"$logs/$room.log" 2>&1 &
done
for room in first last; do
  for _ in $(seq 60); do curl -s "localhost:8797/report?room=$room" | grep -q '"joined":true' && break; sleep 0.5; done
  echo "$room: $(curl -s "localhost:8797/report?room=$room")"
done
