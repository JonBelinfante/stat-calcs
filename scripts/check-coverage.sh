#!/usr/bin/env bash
# script-kind: executable
# Purpose: Require full coverage and report branch coverage (QUA-1).
# Usage: check-coverage.sh [-h | --help]
# Requires: cargo cat git grep rustup
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit
export LC_COLLATE=C

# Environment: PATH is required.
readonly PATH="${PATH:-}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."
# DEV-6: the dated nightly that the proof tools installed has llvm-tools; `nightly` does not.
readonly BRANCH_TOOLCHAIN='nightly-2026-11-25'
# Cargo's own cfg(coverage) flags stay off, so that no code can hide from the measurement.
readonly -a MEASURE=(--locked --workspace --no-cfg-coverage --no-cfg-coverage-nightly)
# The start of a line that defines a function.
readonly QUALIFIERS='(pub(\([a-z]+\))?[[:space:]]+)?((const|async)[[:space:]]+)?'
readonly FUNCTION="^[[:space:]]*${QUALIFIERS}fn[[:space:]]"

source "${SCRIPT_DIR}runtime.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: check-coverage.sh [-h | --help]

Fail on any uncovered line, region or function. Nothing is excluded: there is
no generated code yet. Then report branch coverage from a nightly toolchain.
Run it through build.sh, which supplies the pinned Rust.

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Fail early if a required environment value is missing.
check_environment() {
  if [[ -z "${PATH}" ]]; then
    die 2 'PATH must be set'
  fi
}

# Stop if a source file that defines a function was not measured at all.
check_measured() {
  local report="${1:?report required}"
  local names
  local path

  log INFO 'checking that every source file was measured'
  names="$(git ls-files --cached --others --exclude-standard -- 'crates/*/src/*.rs')"
  while IFS= read -r path; do
    if [[ ! -f "${path}" ]] || grep -q "^SF:.*/${path}\$" "${report}"; then
      continue
    fi
    if grep -qE "${FUNCTION}" "${path}"; then
      printf 'FAIL  not measured, though it has a function: %s\n' "${path}"
      die 1 'a source file was not measured'
    fi
    printf 'note  coverage: no code to measure in %s\n' "${path}"
  done <<< "${names}"
}

# Fail on anything uncovered, or on nothing measured while there are source files.
run_gate() {
  local report='target/coverage.lcov'
  local count=0
  local line

  log INFO 'measuring coverage'
  if grep -rnE 'coverage[[:space:]]*\([[:space:]]*off' crates; then
    printf 'FAIL  a coverage exclusion needs a stated reason (QUA-1); none is set up\n'
    die 1 'coverage is excluded in the code'
  fi
  if ! env CARGO_LLVM_COV_SETUP=no cargo llvm-cov "${MEASURE[@]}" \
    --fail-uncovered-lines 0 \
    --fail-uncovered-regions 0 \
    --fail-uncovered-functions 0; then
    printf 'FAIL  coverage is below 100%%\n'
    die 1 'coverage failed'
  fi
  cargo llvm-cov report --lcov --output-path "${report}"
  # FNF is each file's function count; FN lines repeat a function for each build of it.
  while IFS= read -r line; do
    if [[ "${line}" == 'FNF:'* ]]; then
      count=$(( count + ${line#FNF:} ))
    fi
  done < "${report}"
  (( count > 0 )) || die 1 'no function was measured'
  printf 'note  coverage: 100%% of %s functions, their lines and regions\n' "${count}"
  check_measured "${report}"
}

# Measure branch coverage; it sets no threshold, but the report must be made.
measure_branches() {
  local cargo_path
  local output
  local total
  local -a fields=()
  local -a cmd=(env)

  log INFO "measuring branches with ${BRANCH_TOOLCHAIN}"
  cargo_path="$(env RUSTUP_AUTO_INSTALL=0 rustup which --toolchain "${BRANCH_TOOLCHAIN}" cargo)" ||
    die 1 "${BRANCH_TOOLCHAIN} is not installed"
  cmd+=("PATH=${cargo_path%/cargo}:${PATH}" "RUSTUP_TOOLCHAIN=${BRANCH_TOOLCHAIN}")
  cmd+=(CARGO_LLVM_COV_SETUP=no CARGO_LLVM_COV_TARGET_DIR=target/llvm-cov-branch)
  cmd+=("${cargo_path}" llvm-cov)
  cmd+=("${MEASURE[@]}" --branch)
  output="$("${cmd[@]}")" || die 1 'the branch report failed'
  printf '%s\n' "${output}"
  total="$(grep '^TOTAL' <<< "${output}")" || die 1 'the branch report has no total'
  read -r -a fields <<< "${total}"
  printf 'note  branch coverage (%s): %s of %s branches missed\n' \
    "${BRANCH_TOOLCHAIN}" \
    "${fields[11]}" \
    "${fields[10]}"
}

# Run the gate, then the report.
run_coverage() {
  log INFO 'checking coverage'
  # These could change what is measured.
  unset LLVM_COV LLVM_PROFDATA LLVM_COV_FLAGS LLVM_PROFDATA_FLAGS
  unset CARGO_LLVM_COV_FLAGS CARGO_LLVM_PROFDATA_FLAGS
  run_gate
  measure_branches
}

# Script entry point.
main() {
  start_run_log "$@"

  while (( $# > 0 )); do
    case "${1}" in
      -h | --help)
        usage
        return 0
        ;;
      --)
        shift
        break
        ;;
      -*)
        die 2 "unknown option: ${1} (try --help)"
        ;;
      *)
        die 2 "unexpected argument: ${1} (try --help)"
        ;;
    esac
  done

  (( $# == 0 )) || die 2 "unexpected argument: ${1} (try --help)"
  check_environment
  require_commands cargo cat git grep rustup

  (
    cd -- "${PROJECT_DIR}"
    run_coverage
  )
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
