#!/usr/bin/env bash

failures=0

# Phase 1: Structure Check
check_structure() {
    local item

    echo "===== Phase 1: Structure Check ====="

    for item in batches scripts tests/sample_batches; do
        if [[ -d "$item" ]]; then
            echo "[PASS] Directory exists: $item"
        else
            echo "[FAIL] Missing directory: $item"
            ((failures += 1))
        fi
    done

    if [[ -f tests/expected_output.txt ]]; then
        echo "[PASS] Expected output file exists"
    else
        echo "[FAIL] Missing tests/expected_output.txt"
        ((failures += 1))
    fi
}

# Phase 2: Script Hygiene & Syntax
check_scripts() {
    local script
    local first_line

    echo "===== Phase 2: Script Hygiene & Syntax ====="

    for script in scripts/*.sh; do
        [[ -f "$script" ]] || continue

        first_line=$(head -n 1 "$script")

        if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
            echo "[PASS] Valid shebang: $script"
        else
            echo "[FAIL] Invalid shebang: $script"
            ((failures += 1))
        fi

        if [[ -x "$script" ]]; then
            echo "[PASS] Executable: $script"
        else
            echo "[FAIL] Not executable: $script"
            ((failures += 1))
        fi

        if bash -n "$script"; then
            echo "[PASS] Syntax check: $script"
        else
            echo "[FAIL] Syntax error: $script"
            ((failures += 1))
        fi
    done
}

# Phase 3: Secret Scan
check_secrets() {
    local matches

    echo "===== Phase 3: Secret Scan ====="

    matches=$(grep -rnE --exclude="check_ledger.sh" \
        'CARD_NUMBER=|CVV=|SECRET_KEY=' batches/ scripts/ 2>/dev/null)

    if [[ -z "$matches" ]]; then
        echo "[PASS] No secrets found"
    else
        echo "[FAIL] Potential secrets detected:"
        echo "$matches"
        ((failures += 1))
    fi
}

# Phase 4: CSV Schema Validation
check_batches() {
    local filepath
    local tx_id category status amount extra
    local valid
    local csv_files

    echo "===== Phase 4: CSV Schema Validation ====="

    shopt -s nullglob
    csv_files=(batches/*.csv)

    if (( ${#csv_files[@]} == 0 )); then
        echo "[FAIL] No CSV files found in batches/"
        ((failures += 1))
        return
    fi

    for filepath in "${csv_files[@]}"; do

        if [[ ! -s "$filepath" ]]; then
            echo "[FAIL] Empty CSV file: $filepath"
            ((failures += 1))
            continue
        fi

        valid=1

        while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id$category$status$amount$extra" ]]; do

            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                echo "[FAIL] Invalid columns in $filepath"
                valid=0
                break
            fi

            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                echo "[FAIL] Invalid status in $filepath: $status"
                valid=0
                break
            fi

            if [[ ! "$amount" =~ ^[0-9]*[1-9][0-9]*$ ]]; then
                echo "[FAIL] Invalid positive amount in $filepath: $amount"
                valid=0
                break
            fi

        done < "$filepath"

        if (( valid == 1 )); then
            echo "[PASS] CSV schema valid: $filepath"
        else
            ((failures += 1))
        fi
    done
}

# Phase 5: Automated Functional Test
check_functional_test() {
    echo "===== Phase 5: Functional Test ====="

    if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        echo "[PASS] Functional test passed"
    else
        echo "[FAIL] Functional test failed"
        ((failures += 1))
    fi
}

# Run All Five Phases
check_structure
check_scripts
check_secrets
check_batches
check_functional_test

# Final Result
if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
