#!/usr/bin/env bash

failures=0

check_structure() {
    local dirs=("batches" "scripts" "tests/sample_batches")
    for d in "${dirs[@]}"; do
        if [[ ! -d "$d" ]]; then
            echo "[FAIL] Missing directory: $d" >&2
            (( failures++ ))
        fi
    done
    if [[ ! -f "tests/expected_output.txt" ]]; then
        echo "[FAIL] Missing file: tests/expected_output.txt" >&2
        (( failures++ ))
    fi
}

check_scripts() {
    shopt -s nullglob
    local scripts=(scripts/*.sh)
    shopt -u nullglob

    if (( ${#scripts[@]} == 0 )); then
        echo "[FAIL] No scripts found in scripts/" >&2
        (( failures++ ))
        return
    fi

    for script in "${scripts[@]}"; do
        local first_line
        first_line=$(head -n 1 "$script")
        if [[ "$first_line" != "#!/usr/bin/env bash" && "$first_line" != "#!/bin/bash" ]]; then
            echo "[FAIL] Invalid shebang in $script: $first_line" >&2
            (( failures++ ))
        fi
        if [[ ! -x "$script" ]]; then
            echo "[FAIL] Script is not executable: $script" >&2
            (( failures++ ))
        fi
        if ! bash -n "$script"; then
            echo "[FAIL] Syntax error in $script" >&2
            (( failures++ ))
        fi
    done
}

check_secrets() {
    local matches
    matches=$(grep -rnE --exclude="check_ledger.sh" "(CARD_NUMBER=|CVV=|SECRET_KEY=)" batches/ scripts/ 2>/dev/null)
    if [[ -n "$matches" ]]; then
        echo "[FAIL] Potential secret leak detected:" >&2
        echo "$matches" >&2
        (( failures++ ))
    fi
}

check_batches() {
    shopt -s nullglob
    local files=(batches/*.csv)
    shopt -u nullglob

    if (( ${#files[@]} == 0 )); then
        echo "[FAIL] No CSV files found in batches/" >&2
        (( failures++ ))
        return
    fi

    for file in "${files[@]}"; do
        if [[ ! -s "$file" ]]; then
            echo "[FAIL] CSV file is empty: $file" >&2
            (( failures++ ))
            continue
        fi
        local line_num=0
        while IFS=, read -r tx_id category status amount extra; do
            (( line_num++ ))
            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                echo "[FAIL] Invalid column count in $file line $line_num" >&2
                (( failures++ ))
            fi
            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                echo "[FAIL] Invalid status '$status' in $file line $line_num" >&2
                (( failures++ ))
            fi
            if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
                echo "[FAIL] Invalid amount '$amount' in $file line $line_num" >&2
                (( failures++ ))
            fi
        done < "$file"
    done
}

check_functional_test() {
    if ! diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
        echo "[FAIL] Functional test diff mismatch!" >&2
        (( failures++ ))
    fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
