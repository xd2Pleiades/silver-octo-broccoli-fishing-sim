#!/bin/sh
# Headless tests. Usage: godot/test.sh [name-filter]   e.g. godot/test.sh ship
# Fails on a failed check, a parse error or any runtime script error.
cd "$(dirname "$0")"
G="${GODOT:-$(sh ./get_godot.sh)}"
L=$(mktemp)
flock .import.lock "$G" --headless --path . --import >"$L" 2>&1
timeout 170 "$G" --headless --path . -s tests/run_tests.gd -- "$@" >"$L" 2>&1
C=$?
cat "$L"
if grep -qE "SCRIPT ERROR|Parse Error|Compile Error|Failed to load script" "$L"; then echo "RESULT: FAIL (script errors)"; rm -f "$L"; exit 1; fi
rm -f "$L"
if [ $C -ne 0 ]; then echo "RESULT: FAIL"; exit 1; fi
echo "RESULT: PASS"
