#!/usr/bin/env bash
# Smoke test for NutriTracker: exercises the main menu flows via piped input.
# Run from the project root: bash tests/smoke.sh
set -euo pipefail

BIN="${BIN:-./nutritracker}"
PASS=0
FAIL=0

check() {
    local desc="$1" expected="$2" output="$3"
    if echo "$output" | grep -qF -- "$expected"; then
        echo "PASS: $desc"
        PASS=$((PASS + 1))
    else
        echo "FAIL: $desc (expected to find: $expected)"
        FAIL=$((FAIL + 1))
    fi
}

# Test 1: startup + view food database + exit
out=$(printf '2\n8\n' | "$BIN" 2>&1)
check "startup banner"       "NutriTracker"                "$out"
if echo "$out" | grep -qE "Loaded [0-9]+ food\(s\)"; then
    echo "PASS: loaded foods count"
    PASS=$((PASS + 1))
else
    echo "FAIL: loaded foods count"
    FAIL=$((FAIL + 1))
fi
check "food database header" "FOOD DATABASE"               "$out"
check "goodbye on exit"      "Goodbye!"                     "$out"

# Test 2: daily report (no entries today expected, or entries if same day)
out=$(printf '7\n8\n' | "$BIN" 2>&1)
check "daily report header"  "Daily Nutrition Report"      "$out"
check "disclaimer present"   "not medical recommendations" "$out"

# Test 3: select diet + exit
out=$(printf '1\n3\n8\n' | "$BIN" 2>&1)
check "diet selection menu"  "SELECT DIET CATEGORY"        "$out"
check "diet set confirmation" "Diet set to High Protein"   "$out"

# Test 4: invalid input handling
out=$(printf 'abc\n99\n8\n' | "$BIN" 2>&1)
check "invalid input rejected" "Invalid input"              "$out"

# Test 5: evaluate food for diet
out=$(printf '3\n1\n8\n' | "$BIN" 2>&1)
check "evaluate food header"  "Boiled Egg"                  "$out"
check "evaluate disclaimer"   "not medical recommendations" "$out"

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
