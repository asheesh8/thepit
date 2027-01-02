#!/bin/bash
# Lays out the Kotlin code the way docs/engineering/code-rules.md asks: one statement a line, 120 characters.
# android/layout.sh        rewrites the files
# android/layout.sh check  changes nothing, and fails if a file would change. GitHub runs this on every push.
set -euo pipefail
cd "$(dirname "$0")"
# A line is counted in letters, not bytes.
export LC_ALL=C.UTF-8

version=0.64
sum=5b3d5286fd2defcc7dc8e28c21ddf156cc6b2d8682bdcd929ce4333e7a6201f2
formatter="${XDG_CACHE_HOME:-$HOME/.cache}/ktfmt-$version.jar"
if [ ! -f "$formatter" ]; then
  mkdir -p "$(dirname "$formatter")"
  address="https://repo1.maven.org/maven2/com/facebook/ktfmt/$version/ktfmt-$version-with-dependencies.jar"
  curl --fail --silent --show-error --location --retry 3 --output "$formatter.part" "$address"
  echo "$sum  $formatter.part" | sha256sum --check --quiet
  mv "$formatter.part" "$formatter"
fi

ktfmt() {
  find app data rules -name '*.kt' -not -path '*/build/*' -print0 |
    xargs -0 java -jar "$formatter" --kotlinlang-style --enable-editorconfig --quiet "$@"
}

if [ "${1:-}" != check ]; then
  ktfmt
  exit
fi

if ! ktfmt --dry-run --set-exit-if-changed; then
  echo "These files aren't laid out. Run android/layout.sh"
  exit 1
fi

# The formatter can't shorten a comment, so it says nothing about a long one.
# Words on the screen may be longer, because breaking them makes them harder to search for.
if long=$(grep -rnE --include='*.kt' '^.{121,}' app data rules | grep -E '^[^:]+:[0-9]+: *(//|/?\*)'); then
  echo "Comments over 120 characters:"
  echo "$long"
  exit 1
fi
# A rule in a screen can't be tested without the screen. Saved data changes through a named action.
if by_hand=$(grep -rnE --include='*.kt' '(ledger|playbook)\.(change|keep) *\{' app/src/shared app/src/main); then
  echo "A screen changes saved data by hand:"
  echo "$by_hand"
  exit 1
fi
