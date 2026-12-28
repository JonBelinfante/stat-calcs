#!/usr/bin/env bash
# script-kind: executable
# Purpose: Fail on a function with cyclomatic complexity over 8 (QUA-4).
# Usage: check-complexity.sh [-h | --help]
# Requires: cat git grep lizard
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit
export LC_COLLATE=C

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."
readonly FORGIVE='#[[:space:]]*lizard[[:space:]]+forgive|GENERATED CODE'

source "${SCRIPT_DIR}runtime.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: check-complexity.sh [-h | --help]

Run lizard over every Rust and Python file git tracks or would add. A comment
that tells lizard to forgive or skip code also fails the check.

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Check every source file there is, and say so when there is none.
run_lizard() {
  local names
  local path
  local output
  local -a files=()

  log INFO 'measuring complexity'
  names="$(git -c core.quotePath=false ls-files --cached --others --exclude-standard \
    -- \
    '*.rs' \
    '*.py')"
  while IFS= read -r path; do
    if [[ -f "${path}" ]]; then
      files+=("${path}")
    fi
  done <<< "${names}"
  if (( ${#files[@]} == 0 )); then
    printf 'note  complexity: no source files to measure\n'
    return 0
  fi
  if grep -nE "${FORGIVE}" "${files[@]}"; then
    die 1 'FAIL  a comment hides code from lizard'
  fi
  [[ ! -e whitelizard.txt ]] || die 1 'FAIL  whitelizard.txt would hide functions from lizard'
  if ! output="$(lizard -C 8 "${files[@]}")"; then
    printf '%s\n' "${output}"
    printf 'FAIL  complexity over 8\n'
    die 1 'lizard failed'
  fi
  printf '%s\n' "${output}"
  [[ "${output}" == *'file analyzed'* ]] || die 1 'lizard analysed nothing'
  printf 'note  complexity: %d files measured\n' "${#files[@]}"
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
  require_commands cat git grep lizard

  (
    cd -- "${PROJECT_DIR}"
    run_lizard
  )
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
