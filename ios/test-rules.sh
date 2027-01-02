#!/bin/bash
# Checks on Linux or a Mac, in about a minute, that the trading rules stand on their own, and runs their tests.
set -euo pipefail
cd "$(dirname "$0")"

# Fails when a rule leans on a file, a store, the server or a screen.
ONLY_RULES=1 swift build --scratch-path .build/only-rules
swift test --filter RuleTests
