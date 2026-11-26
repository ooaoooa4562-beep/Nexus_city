#!/usr/bin/env bash
set -euo pipefail
project=$(cd "$(dirname "$0")/.." && pwd)
test_data=$(mktemp -d)
trap 'rm -rf "$test_data"' EXIT
export XDG_DATA_HOME="$test_data/data" NEXUS_TEST_SLOT=1
mkdir -p "$XDG_DATA_HOME"
timeout 120 godot --headless --path "$project/game" --script "$project/tests/campaign.gd" 2>&1 | tee "$test_data/run.log"
if grep -Eq 'SCRIPT ERROR|^ERROR:|FAIL  ' "$test_data/run.log"; then exit 1; fi
