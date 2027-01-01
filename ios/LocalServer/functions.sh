#!/bin/bash
# Tries the notify and call-routes functions end to end: a message goes in, and pretend Apple and Google servers
# on this machine write down what reaches them. Start the local server first: KEEP=1 ./test.sh
set -euo pipefail
cd "$(dirname "$0")"
certificates=(); [ -z "${CERTIFICATES:-}" ] || certificates=(-v "$CERTIFICATES":/certificates.pem:ro -e DENO_CERT=/certificates.pem)
docker run --rm --network host "${certificates[@]}" -v "$PWD/../..":/repo:ro -v deno-cache:/deno-dir -w /repo \
  denoland/deno:latest test --allow-all --no-lock --no-check --node-modules-dir=none ios/LocalServer/functions.test.ts
