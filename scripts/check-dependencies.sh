#!/usr/bin/env bash
# script-kind: executable
# Purpose: Fail on a known vulnerability (DEP-4) or a disallowed licence (OSS-2).
# Usage: check-dependencies.sh [-h | --help] [--audit-only]
# Requires: cargo cat grep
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

source "${SCRIPT_DIR}runtime.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: check-dependencies.sh [-h | --help] [--audit-only]

Run cargo audit on Cargo.lock, then cargo deny on licences, bans and sources
against deny.toml. Run it through build.sh, which supplies the pinned Rust.

Options:
  --audit-only  run cargo audit only, for a scheduled run

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Say how much there is to look at, so that an empty list is not read as a clean one.
report_scope() {
  local count

  count="$(grep -c '^source = ' Cargo.lock)" || count=0
  printf 'note  dependencies: %s external in Cargo.lock\n' "${count}"
}

# Fail on a known vulnerability, and on any file that would hide one.
run_audit() {
  log INFO 'auditing'
  [[ ! -e .cargo/audit.toml ]] || die 1 '.cargo/audit.toml could hide an advisory'
  cargo audit --file Cargo.lock || die 1 'cargo audit failed'
}

# Run the audit and, unless only it was asked for, the licence check.
run_checks() {
  local audit_only="${1:?true or false required}"

  report_scope
  run_audit
  if [[ "${audit_only}" == 'false' ]]; then
    cargo deny --locked check licenses bans sources || die 1 'cargo deny failed'
  fi
}

# Script entry point.
main() {
  local audit_only='false'

  start_run_log "$@"

  while (( $# > 0 )); do
    case "${1}" in
      -h | --help)
        usage
        return 0
        ;;
      --audit-only)
        audit_only='true'
        shift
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
  require_commands cargo cat grep

  (
    cd -- "${PROJECT_DIR}"
    run_checks "${audit_only}"
  )
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
