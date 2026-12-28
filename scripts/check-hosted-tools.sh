#!/usr/bin/env bash
# script-kind: executable
# Purpose: Check what a GitHub runner installed, and say what it cannot check (LOC-7).
# Usage: check-hosted-tools.sh [-h | --help]
# Requires: cat shasum
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit

# Environment: HOSTED_TOOLS, the folder of checker files, is required.
readonly HOSTED_TOOLS="${HOSTED_TOOLS:-}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."
readonly CONFIG="${PROJECT_DIR}/config/tools.yaml"
readonly VERSION_PATTERN='[0-9]+(\.[0-9]+)+'

source "${SCRIPT_DIR}runtime.sh"
source "${SCRIPT_DIR}toollist.sh"
source "${SCRIPT_DIR}checkers.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: check-hosted-tools.sh [-h | --help]

Compare the tools a GitHub runner installed with config/tools.yaml, and the
checker files in HOSTED_TOOLS with their published checksums. Print a note for
each thing the runner cannot check. build.sh runs it when HOSTED_TOOLS is set.

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Fail early if a required environment value is missing.
check_environment() {
  if [[ -z "${HOSTED_TOOLS}" ]]; then
    die 2 'HOSTED_TOOLS must be set'
  fi
}

# Compare the version a command prints with the recorded one.
match_version() {
  local name="${1:?name required}"
  local output
  local found=''
  local -a cmd=("${@:2}")

  output="$("${cmd[@]}" 2>&1)" || output=''
  if [[ "${output}" =~ ${VERSION_PATTERN} ]]; then
    found="${BASH_REMATCH[0]}"
  fi
  toollist::match "${CONFIG}" "${name}" "${found}"
}

# Compare the checker files with their published checksums.
match_checkers() {
  local row
  local rows
  local actual
  local -a fields=()

  log INFO 'checking the checker files'
  rows="$(checkers::list)"
  while IFS= read -r row; do
    read -r -a fields <<< "${row}"
    actual="$(shasum -a 256 "${HOSTED_TOOLS}/${fields[0]}check.pyz" 2>&1)" || actual=''
    [[ "${actual%% *}" == "${fields[2]}" ]] ||
      toollist::failure "checksum of ${fields[0]}check.pyz is not the published one"
  done <<< "${rows}"
}

# Run every comparison, printing one line for each difference.
run_matches() {
  local name
  local pinned

  log INFO 'comparing the hosted tools'
  match_checkers
  pinned="$(toollist::value "${CONFIG}" rust-pinned)"
  match_version rust-pinned rustup run "${pinned:-none}" rustc --version
  for name in cargo-llvm-cov cargo-mutants cargo-audit cargo-deny; do
    match_version "${name}" cargo "${name#cargo-}" --version
  done
  match_version lizard lizard --version
  match_version elan elan --version
  match_version gitleaks gitleaks version
}

# Say what is left to this Mac, then give one result.
compare_hosted() {
  local differences

  log INFO 'comparing the hosted set-up'
  printf 'note  hosted: not checked here: Claude Code and its standards plugins\n'
  printf 'note  hosted: not checked here: the built Aeneas and Charon checkouts, and opam\n'
  printf 'note  hosted: Aeneas and Charon are the released binaries of the pinned commit\n'
  printf 'note  hosted: not checked here: Maxima, samply, mkcert, testssl, Prometheus, Grafana\n'
  printf 'note  hosted: versions not compared: git, gh, bash, python, rustup, stable, nightly\n'
  printf 'note  hosted: the tools are the runner and Homebrew ones; cargo-fuzz is not installed\n'
  differences="$(run_matches)"
  if [[ -n "${differences}" ]]; then
    printf '%s\n' "${differences}"
    die 1 'the hosted tool check failed'
  fi
  printf 'PASS  hosted tools\n'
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
  require_commands cat shasum

  compare_hosted
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
