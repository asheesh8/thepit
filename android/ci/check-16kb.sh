#!/bin/bash
# Checks that the 64-bit machine code in an app can be loaded in pieces of 16 KB. Usage: check-16kb.sh <apk>
set -euo pipefail
zipalign=$(ls "$ANDROID_HOME"/build-tools/*/zipalign | sort -V | tail -1)
"$zipalign" -c -P 16 4 "$1"
folder=$(mktemp -d)
unzip -q "$1" 'lib/arm64-v8a/*' 'lib/x86_64/*' -d "$folder"
find "$folder" -name '*.so' | while read -r library; do
  # The last word of each LOAD line is the size of its pieces.
  smallest=$(readelf -lW "$library" | awk '$1 == "LOAD" { print $NF }' | while read -r size; do echo $((size)); done | sort -n | head -1)
  echo "$(basename "$library") $smallest"
  [ "$smallest" -ge 16384 ]
done
