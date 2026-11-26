#!/usr/bin/env bash
set -euo pipefail
project=$(cd "$(dirname "$0")/.." && pwd)
output="$project/build"
mkdir -p "$output"
: "${NEXUS_KEYSTORE:?Set the local Android signing keystore path}"
: "${NEXUS_KEY_PASSWORD:?Set the Android signing password}"
: "${ANDROID_HOME:?Set the Android SDK path}" "${JAVA_HOME:?Set the JDK path}"
signer="$ANDROID_HOME/build-tools/${NEXUS_BUILD_TOOLS:-35.0.0}/apksigner"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 "$project/tools/check_budget.py"
godot --headless --editor --path "$project/game" --import
python3 "$project/tools/android_settings.py"
godot --headless --path "$project/game" --export-release Windows "$work/NEXUS-CITY.exe"
godot --headless --path "$project/game" --export-release Android "$work/unsigned.apk"
"$signer" sign --ks "$NEXUS_KEYSTORE" --ks-key-alias "${NEXUS_KEY_ALIAS:-nexus}" \
  --ks-pass env:NEXUS_KEY_PASSWORD --key-pass env:NEXUS_KEY_PASSWORD \
  --out "$work/NEXUS-CITY.apk" "$work/unsigned.apk"
"$signer" verify --verbose --print-certs "$work/NEXUS-CITY.apk"
python3 "$project/tools/check_budget.py" --release "$work"
for file in NEXUS-CITY.exe NEXUS-CITY.apk SHA256SUMS.txt; do
  mv "$work/$file" "$output/$file"
done
