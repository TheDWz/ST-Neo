#!/usr/bin/env bash
# Runs the test suite as N Godot processes in parallel (default: half the cores), each a share of the tests
# (run.gd's SHARD=i/n), then prints the failures, the slow tests and the summed totals. ST_DATA / ST_IMPORT / ONLY pass
# through (ONLY=test_zip,test_touch runs only those files).
# Usage: GODOT=/path/to/godot tools/test_parallel.sh [N]
set -u
root="$(cd "$(dirname "$0")/.." && pwd)"
godot="${GODOT:-godot}"
n="${1:-$(( $(nproc) / 2 ))}"
logs="$(mktemp -d)"
for i in $(seq 0 $((n - 1))); do
	SHARD="$i/$n" "$godot" --headless --path "$root/game" -s res://tests/run.gd > "$logs/$i.log" 2>&1 &
done
wait
grep -h -A3 "^FAIL" "$logs"/*.log
grep -h "leaked" "$logs"/*.log
grep -h "^ok .* s)$" "$logs"/*.log | sort -t"(" -k2 -rn | head -5
awk '/ passed, .* failed, .* skipped/ {p += $1; f += $3; s += $5; k++}
	END {printf "%d passed, %d failed, %d skipped (%d of '"$n"' shards reported)\n", p, f, s, k; exit (f > 0 || k < '"$n"')}' "$logs"/*.log
status=$?
rm -rf "$logs"
exit $status
