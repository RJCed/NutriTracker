#!/usr/bin/env bash
# Exhaustive scenario runner: feeds every menu path through a binary.
# Usage: bash scenarios.sh <binary> <label>
set -uo pipefail
BIN="$1"
LABEL="$2"
TOTAL=0
ERRORS=0

run_scenario() {
    local name="$1" input="$2"
    TOTAL=$((TOTAL + 1))
    local out
    out=$(printf "$input" | "$BIN" 2>&1)
    local rc=$?
    # Check for sanitizer/valgrind error markers
    if echo "$out" | grep -qiE "ERROR: AddressSanitizer|runtime error:|LeakSanitizer|definitely lost|indirectly lost|possibly lost|still reachable|ERROR SUMMARY: [1-9]"; then
        echo "  [$LABEL] FAIL: $name"
        echo "$out" | grep -iE "ERROR|runtime error|lost|reachable" | head -5 | sed 's/^/    /'
        ERRORS=$((ERRORS + 1))
    fi
    if [ $rc -ne 0 ] && [ $rc -ne 1 ]; then
        # exit code 1 is fine (corrupted file tests), others may indicate crash
        echo "  [$LABEL] WARN: $name exited with code $rc"
    fi
}

echo "=== Scenarios: $LABEL ==="

# 1. Simple exit
run_scenario "exit immediately" '8\n'

# 2. EOF (no input)
run_scenario "EOF no input" ''

# 3. View database + exit
run_scenario "view database" '2\n8\n'

# 4. All diets select + exit
for d in 1 2 3 4 5 6 7 8; do
    run_scenario "select diet $d" "1\n${d}\n8\n"
done

# 5. Evaluate every food under every diet (sample: foods 1,3,7,11,14 under diets 1-8)
for diet in 1 2 3 4 5 6 7 8; do
    for food in 1 3 7 11 14; do
        if [ "$diet" = "2" ]; then
            run_scenario "eval diet=$diet food=$food" "1\n${diet}\n3\n${food}\n2\n8\n"
        else
            run_scenario "eval diet=$diet food=$food" "1\n${diet}\n3\n${food}\n8\n"
        fi
    done
done

# 6. Evaluate non-existent food
run_scenario "eval invalid ID 999" '3\n999\n8\n'
run_scenario "eval invalid ID 0" '3\n0\n8\n'

# 7. Add custom food (valid)
run_scenario "add food valid" '4\nTest Food\n100\n5\n10\n2\n1\n3\n0\n10\n8\n'

# 8. Add food with invalid name (comma)
run_scenario "add food comma name" '4\nBad,Name\n8\n'

# 9. Add food with added sugar > total sugar
run_scenario "add food sugar overflow" '4\nSugarBomb\n100\n1\n1\n1\n1\n5\n10\n0\n8\n'

# 10. Add food with negative calories
run_scenario "add food negative cal" '4\nNegFood\n-100\n8\n'

# 11. Add food with non-numeric input
run_scenario "add food non-numeric" '4\nBadNum\nabc\n8\n'

# 12. Add food EOF mid-input
run_scenario "add food EOF mid" '4\nPartialFood\n100\n'

# 13. Record intake valid
run_scenario "record intake" '6\n1\n2\n8\n'

# 14. Record intake invalid food
run_scenario "record invalid food" '6\n999\n8\n'

# 15. Record intake zero servings
run_scenario "record zero servings" '6\n1\n0\n8\n'

# 16. Record intake negative servings
run_scenario "record negative servings" '6\n1\n-5\n8\n'

# 17. Record intake EOF mid
run_scenario "record EOF mid" '6\n1\n'

# 18. Daily report (empty)
run_scenario "report empty" '7\n8\n'

# 19. Record + report
run_scenario "record then report" '6\n3\n2\n6\n4\n1\n7\n8\n'

# 20. Set calorie target valid
run_scenario "set target 2500" '5\n2500\n8\n'

# 21. Set calorie target zero
run_scenario "set target zero" '5\n0\n8\n'

# 22. Set calorie target negative
run_scenario "set target negative" '5\n-500\n8\n'

# 23. Set target non-numeric
run_scenario "set target abc" '5\nabc\n8\n'

# 24. Invalid menu inputs
run_scenario "menu abc" 'abc\n8\n'
run_scenario "menu 99" '99\n8\n'
run_scenario "menu 0" '0\n8\n'
run_scenario "menu -1" '-1\n8\n'
run_scenario "menu empty line" '\n8\n'
run_scenario "menu float" '3.5\n8\n'
run_scenario "menu whitespace" '   \n8\n'

# 25. Long input line (200 chars)
run_scenario "menu long line" "$(printf '%0.sA' {1..200})\n8\n"

# 26. Diet out of range
run_scenario "diet 0" '1\n0\n8\n'
run_scenario "diet 9" '1\n9\n8\n'

# 27. Calorie deficit with huge servings (overflow check)
run_scenario "deficit huge servings" '1\n2\n3\n5\n1e10\n8\n'

# 28. Calorie deficit with tiny servings
run_scenario "deficit tiny servings" '1\n2\n3\n5\n0.001\n8\n'

# 29. Multiple operations in sequence
run_scenario "full session" '2\n4\nCombo Food\n200\n15\n20\n5\n2\n8\n1\n50\n6\n1\n1\n6\n2\n2\n7\n1\n1\n3\n1\n5\n1800\n7\n8\n'

# 30. EOF during diet selection
run_scenario "EOF in diet select" '1\n'

# 31. EOF during evaluate
run_scenario "EOF in evaluate" '3\n'

# 32. EOF during record
run_scenario "EOF in record" '6\n'

# 33. Very large food ID in evaluate
run_scenario "eval huge ID" '3\n2147483647\n8\n'

echo "=== $LABEL: $TOTAL scenarios, $ERRORS errors ==="
[ "$ERRORS" -eq 0 ]
