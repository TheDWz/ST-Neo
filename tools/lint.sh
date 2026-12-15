#!/usr/bin/env bash
# Lints the game's GDScript with gdlint (pip/uv: gdtoolkit 4), using game/gdlintrc. Exit 1 on any problem.
set -euo pipefail
cd "$(dirname "$0")/../game"
find . -name '*.gd' -not -path './addons/*' -not -path './.godot/*' -print0 | sort -z | xargs -0 gdlint
