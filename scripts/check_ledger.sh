#!/usr/bin/env bash

failures=0

pass() { echo "[PASS] $1"; }
fail() { echo "[FAIL] $1" >&2; failures=$((failures + 1)); }

# Phase 1 - Structure
check_structure() {
  local dir
  echo "== Phase 1: Structure =="
  for dir in batches scripts tests/sample_batches; do
    if [[ -d "$dir" ]]; then pass "Directory $dir exists"; else fail "Missing directory: $dir"; fi
  done
  if [[ -f tests/expected_output.txt ]]; then
    pass "tests/expected_output.txt exists"
  else
    fail "Missing file: tests/expected_output.txt"
  fi
}

# Phase 2 - Script hygiene & syntax
check_scripts() {
  local script first_line
  echo "== Phase 2: Script Hygiene & Syntax =="
  for script in scripts/*.sh; do
    first_line="$(head -n 1 "$script")"
    first_line="${first_line%$'\r'}"
    if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
      pass "$script has valid shebang"
    else
      fail "$script has invalid shebang"
    fi
    if [[ -x "$script" ]]; then pass "$script is executable"; else fail "$script is not executable"; fi
    if bash -n "$script"; then pass "$script syntax OK"; else fail "$script has syntax errors"; fi
  done
}

# Phase 3 - Secret scan
check_secrets() {
  echo "== Phase 3: Secret Scan =="
  if grep -rnE --exclude="check_ledger.sh" "CARD_NUMBER=|CVV=|SECRET_KEY=" batches/ scripts/; then
    fail "Secret pattern found in batches/ or scripts/"
  else
    pass "No secrets found"
  fi
}

# Phase 4 - CSV schema validation
check_batches() {
  local file line_no tx_id category status amount extra
  echo "== Phase 4: CSV Schema Validation =="
  for file in batches/*.csv; do
    if [[ ! -s "$file" ]]; then
      fail "$file is empty or missing"
      continue
    fi
    line_no=0
    while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
      line_no=$((line_no + 1))
      amount="${amount%$'\r'}"
      extra="${extra%$'\r'}"
      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        fail "$file:$line_no must have exactly 4 columns"
      fi
      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        fail "$file:$line_no invalid status '$status'"
      fi
      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        fail "$file:$line_no invalid amount '$amount'"
      fi
    done < "$file"
  done
}

# Phase 5 - Functional test
check_functional_test() {
  echo "== Phase 5: Functional Test =="
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt; then
    pass "Report matches expected output"
  else
    fail "Report differs from tests/expected_output.txt"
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
