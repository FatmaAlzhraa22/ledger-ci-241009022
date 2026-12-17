#!/usr/bin/env bash

failures=0

check_structure() {
  local dir
  for dir in batches scripts tests/sample_batches; do
    if [[ -d "$dir" ]]; then
      echo "[PASS] directory exists: $dir"
    else
      echo "[FAIL] missing directory: $dir"
      failures=$(( failures + 1 ))
    fi
  done
  if [[ -f tests/expected_output.txt ]]; then
    echo "[PASS] file exists: tests/expected_output.txt"
  else
    echo "[FAIL] missing file: tests/expected_output.txt"
    failures=$(( failures + 1 ))
  fi
}

check_scripts() {
  local script first_line
  for script in scripts/*.sh; do
    first_line=$(head -n 1 "$script")
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      echo "[PASS] shebang ok: $script"
    else
      echo "[FAIL] bad shebang: $script"
      failures=$(( failures + 1 ))
    fi

    if [[ -x "$script" ]]; then
      echo "[PASS] executable: $script"
    else
      echo "[FAIL] not executable: $script"
      failures=$(( failures + 1 ))
    fi

    if bash -n "$script"; then
      echo "[PASS] syntax ok: $script"
    else
      echo "[FAIL] syntax error: $script"
      failures=$(( failures + 1 ))
    fi
  done
}

check_secrets() {
  local matches
  matches=$(grep -rnE --exclude="check_ledger.sh" "CARD_NUMBER=|CVV=|SECRET_KEY=" batches scripts)
  if [[ -n "$matches" ]]; then
    echo "[FAIL] possible secret leak found:"
    echo "$matches"
    failures=$(( failures + 1 ))
  else
    echo "[PASS] no secrets found"
  fi
}

check_batches() {
  local file line_no tx_id category status amount extra
  for file in batches/*.csv; do
    if [[ ! -s "$file" ]]; then
      echo "[FAIL] empty file: $file"
      failures=$(( failures + 1 ))
      continue
    fi
    line_no=0
    while IFS=, read -r tx_id category status amount extra; do
      line_no=$(( line_no + 1 ))
      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] $file:$line_no wrong column count"
        failures=$(( failures + 1 ))
      elif [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] $file:$line_no invalid status '$status'"
        failures=$(( failures + 1 ))
      elif [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] $file:$line_no invalid amount '$amount'"
        failures=$(( failures + 1 ))
      fi
    done < "$file"
    echo "[INFO] checked $file"
  done
}

check_functional_test() {
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    echo "[PASS] functional test"
  else
    echo "[FAIL] functional test: output differs from expected"
    failures=$(( failures + 1 ))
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
