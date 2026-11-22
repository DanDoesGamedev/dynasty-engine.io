#!/usr/bin/env bash
# Parse-check every GDScript file (fast compile errors before running tests).
cd "$(dirname "$0")/.."
fail=0
for f in $(find engine ui tools tests -name '*.gd'); do
  out=$(./godot.sh --headless --path . --check-only -s "res://$f" 2>&1 | grep -E "Parse Error|Compile Error|error\(" )
  if [ -n "$out" ]; then echo "== $f"; echo "$out"; fail=1; fi
done
exit $fail
