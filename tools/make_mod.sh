#!/usr/bin/env bash
# Packs a mod for sharing. Usage: tools/make_mod.sh <mod folder> [out.zip]
# A code mod keeps its scripts and scenes in <mod>/code/mods/<id>/ (res://mods/<id>/ in the game; its entry is
# main.gd extending StNeoMod): they are zipped into <mod>/code.zip, which the game mounts at start. Then the mod
# (mod.json, content/, themes/, stories/, code.zip; not code/ or source/) is zipped into out.zip, ready for
# "Install from file" or the mods folder. Wiki: Making-a-Mod.
set -euo pipefail
mod=$(cd "$1" && pwd)
id=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["id"])' "$mod/mod.json")
out=$(realpath -m "${2:-$id.zip}")
if [ -d "$mod/code" ]; then
	[ -f "$mod/code/mods/$id/main.gd" ] || { echo "make_mod: $mod/code/mods/$id/main.gd is missing" >&2; exit 1; }
	rm -f "$mod/code.zip"
	(cd "$mod/code" && zip -qr -X "$mod/code.zip" mods)
fi
rm -f "$out"
(cd "$mod" && zip -qr -X "$out" . -x 'code/*' -x 'source/*' -x '*.uid')
echo "make_mod: $out"
