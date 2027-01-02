#!/bin/bash
# Lays out the Swift code the way docs/engineering/code-rules.md asks: one statement a line, 120 characters.
# ios/layout.sh        rewrites the files
# ios/layout.sh check  changes nothing, and fails if a file would change. GitHub runs this on every push.
set -euo pipefail
cd "$(dirname "$0")"
# A line is counted in letters, not bytes.
export LC_ALL=C.UTF-8
code=(Package.swift LocalServer/Tests ScreenShared ThePit ThePitScreen ThePitTests ThePitUITests)

if [ "${1:-}" != check ]; then
  swift format --in-place --recursive --parallel "${code[@]}"
  exit
fi

swift format lint --strict --recursive --parallel "${code[@]}"

# The formatter can't shorten these two, so it says nothing about them.
# Words on the screen may be longer, because breaking them makes them harder to search for.
if long=$(grep -rnE --include='*.swift' '^.{121,}' "${code[@]}" | grep -E '^[^:]+:[0-9]+: *//'); then
  echo "Comments over 120 characters:"
  echo "$long"
  exit 1
fi
# A rule in a screen can't be tested without the screen. Saved data changes through a named action.
if byHand=$(grep -rnE --include='*.swift' '(ledger|playbook)\.(change|keep) *\{' ThePit --exclude=Samples.swift); then
  echo "A screen changes saved data by hand:"
  echo "$byHand"
  exit 1
fi
