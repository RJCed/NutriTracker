#!/usr/bin/env bash
# Comprehensive test suite for NutriTracker.
# Backs up data/, runs all scenarios via piped stdin, restores data/ on exit.
# Run from project root: bash tests/run_tests.sh
set -uo pipefail

BIN="${BIN:-./nutritracker}"
PASS=0
FAIL=0
FAILED_TESTS=()

DATA_DIR="data"
BACKUP_DIR=""

cleanup() {
    if [ -n "$BACKUP_DIR" ] && [ -d "$BACKUP_DIR" ]; then
        rm -rf "$DATA_DIR"
        mkdir "$DATA_DIR"
        cp -r "$BACKUP_DIR"/* "$DATA_DIR/" 2>/dev/null || true
    fi
}
trap cleanup EXIT

# Backup existing data so tests don't corrupt the user's real files
BACKUP_DIR=$(mktemp -d)
cp -r "$DATA_DIR"/* "$BACKUP_DIR/" 2>/dev/null || true

check() {
    local desc="$1" expected="$2" output="$3"
    if echo "$output" | grep -qF -- "$expected"; then
        PASS=$((PASS + 1))
    else
        echo "FAIL: $desc"
        echo "  expected to find: $expected"
        echo "  in output:"
        echo "$output" | head -5 | sed 's/^/    /'
        FAIL=$((FAIL + 1))
        FAILED_TESTS+=("$desc")
    fi
}

check_absent() {
    local desc="$1" unexpected="$2" output="$3"
    if echo "$output" | grep -qF -- "$unexpected"; then
        echo "FAIL: $desc"
        echo "  did NOT expect to find: $unexpected"
        FAIL=$((FAIL + 1))
        FAILED_TESTS+=("$desc")
    else
        PASS=$((PASS + 1))
    fi
}

run() {
    printf "$1" | "$BIN" 2>&1
}

echo "=== NutriTracker Test Suite ==="
echo ""

# Reset settings to known defaults before testing
run '1\n1\n5\n2000\n8\n' > /dev/null

# ---------------------------------------------------------------
# 1. Startup & basic menu
# ---------------------------------------------------------------
echo "--- 1. Startup & basic menu ---"

out=$(run '8\n')
check "startup banner"          "NutriTracker"              "$out"
if echo "$out" | grep -qE "Loaded [0-9]+ food\(s\) and [0-9]+ log entr"; then
    PASS=$((PASS + 1))
else
    echo "FAIL: loads food/log counts"
    FAIL=$((FAIL + 1)); FAILED_TESTS+=("loads food/log counts")
fi
check "shows daily target"      "Daily target: 2000 kcal"  "$out"
check "shows current diet"      "Diet: Balanced Diet"      "$out"
check "goodbye on option 8"     "Goodbye!"                 "$out"

out=$(run '')
check "EOF exits cleanly"       "Input stream closed"      "$out"

# ---------------------------------------------------------------
# 2. View food database (option 2)
# ---------------------------------------------------------------
echo "--- 2. View food database ---"

out=$(run '2\n8\n')
if echo "$out" | grep -qiE "FOOD DATABASE.*\([0-9]+ of 100\)"; then
    PASS=$((PASS + 1))
else
    echo "FAIL: database header"; FAIL=$((FAIL + 1)); FAILED_TESTS+=("database header")
fi
check "column headers"          "AddSugar"                   "$out"
check "shows Boiled Egg"        "Boiled Egg"                 "$out"
check "shows Mango"             "Mango"                      "$out"
check "shows units line"        "per reference serving"      "$out"

# ---------------------------------------------------------------
# 3. Add custom food (option 4)
# ---------------------------------------------------------------
echo "--- 3. Add custom food ---"

# Valid food
out=$(run '4\nTest Protein Bar\n250\n20\n30\n5\n3\n10\n2\n50\n8\n')
if echo "$out" | grep -qE "Added food ID [0-9]+: Test Protein Bar"; then
    PASS=$((PASS + 1))
else
    echo "FAIL: add food success"
    echo "  output:"; echo "$out" | head -5 | sed 's/^/    /'
    FAIL=$((FAIL + 1)); FAILED_TESTS+=("add food success")
fi

# Verify it appears in database
out=$(run '2\n8\n')
check "new food in database"    "Test Protein Bar"           "$out"

# Invalid name with comma
out=$(run '4\nBad,Name\n8\n')
check "reject comma in name"    "Invalid name"               "$out"

# Invalid name with quote
out=$(run '4\nBad"Name\n8\n')
check "reject quote in name"    "Invalid name"               "$out"

# Added sugar > total sugar
out=$(run '4\nSugar Bomb\n100\n1\n1\n1\n1\n5\n10\n0\n8\n')
check "reject added>total sugar" "cannot exceed total sugar" "$out"

# Negative calories (should reject)
out=$(run '4\nNeg Food\n-100\n8\n')
check "reject negative calories" "must not be negative"      "$out"

# Non-numeric calories
out=$(run '4\nBad Num\nabc\n8\n')
check "reject non-numeric input" "Invalid number"            "$out"

# ---------------------------------------------------------------
# 4. Evaluate food for each diet (option 3)
# ---------------------------------------------------------------
echo "--- 4. Evaluate food across diets ---"

# Reset to Balanced Diet (1) for the first eval test
run '1\n1\n8\n' > /dev/null

# Diet 1: Balanced (default)
out=$(run '3\n1\n8\n')
check "balanced diet eval"      "Balanced Diet guidance"     "$out"
check "balanced shows % target" "of your 2000 kcal daily target" "$out"

# Diet 2: Calorie Deficit — needs servings input
out=$(run '1\n2\n3\n3\n2\n8\n')
check "calorie deficit eval"    "Calorie Deficit"            "$out"
check "shows total kcal"        "165 kcal/serving x 2 serving" "$out"
check "shows remaining"         "Fits within target"         "$out"

# Diet 3: High Protein — Chicken Breast (31g protein, MEETS)
out=$(run '1\n3\n3\n3\n8\n')
check "high protein MEETS"      "MEETS (31 g)"               "$out"

# Diet 3: High Protein — Banana (1.3g, DOES NOT MEET)
out=$(run '1\n3\n3\n4\n8\n')
check "high protein DOES NOT MEET" "DOES NOT MEET"           "$out"

# Diet 4: Low Carb — Chicken Breast (0g carbs, MEETS)
out=$(run '1\n4\n3\n3\n8\n')
check "low carb MEETS"          "MEETS (0 g)"                "$out"

# Diet 5: Low Fat — Banana (0.4g fat, MEETS)
out=$(run '1\n5\n3\n4\n8\n')
check "low fat MEETS"           "MEETS (0.4 g)"              "$out"

# Diet 6: Low Sodium — Banana (1mg, MEETS)
out=$(run '1\n6\n3\n4\n8\n')
check "low sodium MEETS"        "MEETS (1 mg)"               "$out"

# Diet 7: Low Added Sugar — most foods have 0 added sugar
out=$(run '1\n7\n3\n1\n8\n')
check "low added sugar MEETS"   "MEETS (0 g)"                "$out"

# Diet 8: High Fiber — Broccoli (5.1g, MEETS)
out=$(run '1\n8\n3\n11\n8\n')
check "high fiber MEETS"        "MEETS (5.1 g)"              "$out"

# Evaluate non-existent food ID
out=$(run '3\n999\n8\n')
check "evaluate invalid ID"     "No food with ID 999 exists" "$out"

# ---------------------------------------------------------------
# 5. Record intake (option 6)
# ---------------------------------------------------------------
echo "--- 5. Record intake ---"

# Valid record
out=$(run '6\n1\n2\n8\n')
check "record intake success"   "Recorded Boiled Egg (ID 1) x 2 serving(s)" "$out"

# Invalid food ID
out=$(run '6\n999\n8\n')
check "record invalid food ID"  "No food with ID 999 exists" "$out"

# Zero servings (should reject)
out=$(run '6\n1\n0\n8\n')
check "reject zero servings"    "greater than zero"          "$out"

# Negative servings
out=$(run '6\n1\n-1\n8\n')
check "reject negative servings" "greater than zero"         "$out"

# ---------------------------------------------------------------
# 6. Daily report (option 7)
# ---------------------------------------------------------------
echo "--- 6. Daily report ---"

# Record some food first, then check report structure
out=$(run '6\n3\n1\n6\n4\n1\n7\n8\n')
check "report header present"   "DAILY NUTRITION REPORT"     "$out"
check "report shows entries"    "Entries today:"             "$out"
check "report shows calories"   "Calories:"                  "$out"
check "report shows target"     "Daily target: 2000 kcal"   "$out"
check "report has disclaimer"   "not medical recommendations" "$out"
# After recording chicken(165)+banana(105) plus earlier entries, should show remaining or exceeding
if echo "$out" | grep -qE "(Remaining within target|Exceeding target by):"; then
    PASS=$((PASS + 1))
else
    echo "FAIL: report shows remaining/exceeding"
    FAIL=$((FAIL + 1))
    FAILED_TESTS+=("report shows remaining/exceeding")
fi

# ---------------------------------------------------------------
# 7. Settings — change diet (option 1)
# ---------------------------------------------------------------
echo "--- 7. Settings ---"

# Change to each diet and verify
for d in 1 2 3 4 5 6 7 8; do
    out=$(run "1\n${d}\n8\n")
    check "diet $d selectable" "Diet set to" "$out"
done

# Out of range diet
out=$(run '1\n9\n8\n')
check "reject diet > 8"         "between 1 and 8"            "$out"

out=$(run '1\n0\n8\n')
check "reject diet 0"           "between 1 and 8"            "$out"

# ---------------------------------------------------------------
# 8. Settings — change calorie target (option 5)
# ---------------------------------------------------------------

out=$(run '5\n2500\n8\n')
check "set target 2500"         "Daily calorie target set to 2500 kcal" "$out"

# Verify it shows on next startup
out=$(run '8\n')
check "target persisted"        "Daily target: 2500 kcal"   "$out"

# Restore target for subsequent tests
run '5\n2000\n8\n' > /dev/null

# Zero target rejected
out=$(run '5\n0\n8\n')
check "reject zero target"      "greater than zero"          "$out"

# Negative target rejected
out=$(run '5\n-500\n8\n')
check "reject negative target"  "greater than zero"          "$out"

# Non-numeric target
out=$(run '5\nabc\n8\n')
check "reject non-numeric target" "Invalid number"           "$out"

# ---------------------------------------------------------------
# 9. Input edge cases
# ---------------------------------------------------------------
echo "--- 9. Input edge cases ---"

# Empty line at menu
out=$(run '\n8\n')
check "empty line at menu"      "Invalid input"              "$out"

# Very long line at menu (should be consumed, not crash)
out=$(printf '%0.sA' {1..200}; printf '\n8\n' | "$BIN" 2>&1)
check "long line handled"       "Invalid input"              "$out"

# Whitespace-only at menu
out=$(run '   \n8\n')
check "whitespace at menu"      "Invalid input"              "$out"

# Float at menu (should be invalid integer)
out=$(run '3.5\n8\n')
check "float at menu rejected"  "Invalid input"              "$out"

# ---------------------------------------------------------------
# 10. Persistence — verify CSV files after operations
# ---------------------------------------------------------------
echo "--- 10. Persistence ---"

# Add a food, then check the CSV
run '4\nPersist Test\n100\n5\n10\n2\n1\n3\n0\n10\n8\n' > /dev/null
if grep -q "Persist Test" "$DATA_DIR/foods.csv"; then
    PASS=$((PASS + 1))
else
    echo "FAIL: food persisted to CSV"
    FAIL=$((FAIL + 1))
    FAILED_TESTS+=("food persisted to CSV")
fi

# Record intake, then check log CSV
run '6\n1\n1\n8\n' > /dev/null
if grep -qE "^[0-9]{4}-[0-9]{2}-[0-9]{2},1,1$" "$DATA_DIR/food_log.csv"; then
    PASS=$((PASS + 1))
else
    echo "FAIL: log entry persisted to CSV"
    FAIL=$((FAIL + 1))
    FAILED_TESTS+=("log entry persisted to CSV")
fi

# Change settings, verify CSV
run '5\n3000\n8\n' > /dev/null
if grep -q "daily_target,3000" "$DATA_DIR/settings.csv"; then
    PASS=$((PASS + 1))
else
    echo "FAIL: settings persisted to CSV"
    FAIL=$((FAIL + 1))
    FAILED_TESTS+=("settings persisted to CSV")
fi
# Restore
run '5\n2000\n8\n' > /dev/null

# ---------------------------------------------------------------
# 11. Calorie deficit over target (option 2 diet, large servings)
# ---------------------------------------------------------------
echo "--- 11. Calorie deficit overflow ---"

out=$(run '1\n2\n3\n5\n20\n8\n')
# White Rice 205 kcal x 20 = 4100 > 2000 target
check "exceeds target message"  "Exceeds the daily target by 2100 kcal" "$out"

# ---------------------------------------------------------------
# Summary
# ---------------------------------------------------------------
echo ""
echo "========================================="
echo "Results: $PASS passed, $FAIL failed"
if [ "$FAIL" -gt 0 ]; then
    echo "Failed tests:"
    for t in "${FAILED_TESTS[@]}"; do
        echo "  - $t"
    done
fi
echo "========================================="

[ "$FAIL" -eq 0 ]
