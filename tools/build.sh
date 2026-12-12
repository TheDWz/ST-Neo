#!/usr/bin/env bash
# Exports ST-Neo for Windows, Linux and macOS into a build folder outside git (default: build/, ignored),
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
# A fresh user:// so the smoke run sees a first start.
smoke_home="$(mktemp -d)"
trap 'rm -rf "$smoke_home"' EXIT
XDG_DATA_HOME="$smoke_home" timeout 60 "$out/linux/ST-Neo.x86_64" --headless -- --smoke | tee "$smoke_home/log"
grep -q "ST-Neo smoke: importer reached" "$smoke_home/log"
echo "build.sh: exports in $out"
