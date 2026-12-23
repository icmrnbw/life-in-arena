#!/usr/bin/env bash
# Exports the arm64 APK for direct installs and verifies its signature.
#
#   tools/export_android.sh          release build -> build/emberpit.apk, signed with the permanent key
#   tools/export_android.sh debug    debug build   -> build/emberpit-debug.apk, signed with this machine's debug key
#
# The permanent key is not in this repository. Pass it as EMBERPIT_KEYSTORE (the file), EMBERPIT_KEY_PASS and, if it is
# not "emberpit", EMBERPIT_KEY_ALIAS. A phone installs an update only over a build signed with the same key, so every
# APK that players get has to be signed with this one: another key means uninstalling the game and losing the saves.
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-release}
mkdir -p build
godot --headless --path . --import >/dev/null 2>&1 || true
if [ "$mode" = release ]; then
  for name in EMBERPIT_KEYSTORE EMBERPIT_KEY_PASS; do
    [ -n "${!name:-}" ] || { echo "$name is not set, see the top of this script" >&2; exit 1; }
  done
  export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$EMBERPIT_KEYSTORE"
  export GODOT_ANDROID_KEYSTORE_RELEASE_USER="${EMBERPIT_KEY_ALIAS:-emberpit}"
  export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$EMBERPIT_KEY_PASS"
  out=build/emberpit.apk
else
  out=build/emberpit-debug.apk
fi
rm -f "$out"
godot --headless --path . "--export-$mode" "Android" "$out" 2>&1 | grep -E "ERROR|error|DONE" || true
/opt/android-sdk/build-tools/35.0.0/apksigner verify --print-certs "$out" 2>&1 | grep -v JAVA_TOOL
ls -la "$out"
