#!/usr/bin/env bash
# Exports ST-Neo for Windows, Linux and macOS (and Android, if its SDK and templates are there) into a build folder outside git (default: build/, ignored),
# then smoke-tests the Linux export: it must start headless and reach the importer.
# Needs Godot 4.8 with its export templates. Usage: GODOT=/path/to/godot tools/build.sh [out_dir]
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="$(realpath -m "${1:-$root/build}")"
godot="${GODOT:-godot}"
mkdir -p "$out/windows" "$out/linux" "$out/macos"
"$godot" --headless --path "$root/game" --import
"$godot" --headless --path "$root/game" --export-release "Windows" "$out/windows/ST-Neo.exe"
"$godot" --headless --path "$root/game" --export-release "Linux" "$out/linux/ST-Neo.x86_64"
"$godot" --headless --path "$root/game" --export-release "macOS" "$out/macos/ST-Neo.zip"
for f in "$out/windows/ST-Neo.exe" "$out/linux/ST-Neo.x86_64" "$out/macos/ST-Neo.zip"; do
	[ -s "$f" ] || { echo "build.sh: missing export $f" >&2; exit 1; }
done
# Android: a debug-signed APK to sideload. Skipped, with the reason, when the SDK, templates or keystore are missing.
android_home="${ANDROID_HOME:-$HOME/Android/Sdk}"
version="$("$godot" --version)"
templates="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/${version%%.official*}"
keystore="${GODOT_ANDROID_KEYSTORE_DEBUG_PATH:-$HOME/.android/debug.keystore}"
if [ ! -d "$android_home/platform-tools" ] && [ ! -d "$android_home/build-tools" ]; then
	echo "build.sh: skipping Android: no Android SDK at $android_home (set ANDROID_HOME)"
elif [ ! -f "$templates/android_release.apk" ]; then
	echo "build.sh: skipping Android: no android_release.apk in $templates (install Godot's export templates)"
elif [ ! -f "$keystore" ]; then
	echo "build.sh: skipping Android: no debug keystore at $keystore (set GODOT_ANDROID_KEYSTORE_DEBUG_PATH)"
else
	mkdir -p "$out/android"
	export ANDROID_HOME="$android_home"
	# The debug key signs the release build too: it is sideloaded, not published.
	export GODOT_ANDROID_KEYSTORE_DEBUG_PATH="$keystore"
	export GODOT_ANDROID_KEYSTORE_DEBUG_USER="${GODOT_ANDROID_KEYSTORE_DEBUG_USER:-androiddebugkey}"
	export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD="${GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD:-android}"
	export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$GODOT_ANDROID_KEYSTORE_DEBUG_PATH"
	export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$GODOT_ANDROID_KEYSTORE_DEBUG_USER"
	export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD"
	"$godot" --headless --path "$root/game" --export-release "Android" "$out/android/ST-Neo.apk"
	[ -s "$out/android/ST-Neo.apk" ] || { echo "build.sh: missing export $out/android/ST-Neo.apk" >&2; exit 1; }
fi
# A fresh user:// so the smoke run sees a first start.
smoke_home="$(mktemp -d)"
trap 'rm -rf "$smoke_home"' EXIT
XDG_DATA_HOME="$smoke_home" timeout 60 "$out/linux/ST-Neo.x86_64" --headless -- --smoke | tee "$smoke_home/log"
grep -q "ST-Neo smoke: importer reached" "$smoke_home/log"
echo "build.sh: exports in $out"
