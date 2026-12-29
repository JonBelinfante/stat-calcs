#!/usr/bin/env bash
# script-kind: executable
# Purpose: Show that the Git hooks check what is committed and refuse forbidden pushes.
# Usage: test-hooks.sh [-h | --help]
# Requires: cat mktemp
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit

# Environment: TMPDIR defaults to /tmp.
readonly TMPDIR="${TMPDIR:-/tmp}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"

source "${SCRIPT_DIR}runtime.sh"
source "${SCRIPT_DIR}hook.sh"
source "${SCRIPT_DIR}hook-cases.sh"
source "${SCRIPT_DIR}hook-judge-cases.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: test-hooks.sh [-h | --help]

Install the hooks in a scratch repository, with a stand-in build.sh and agent,
and make good and bad commits and pushes to a scratch remote. No model is
called and the real repository is not touched.

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Script entry point.
main() {
  local work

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
  require_commands cat mktemp

  hook::unset_git_environment
  work="$(mktemp -d "${TMPDIR%/}/hooks.XXXXXX")"
  CLEANUP_PATHS+=("${work}")
  hook_cases::all "${work}" "${SCRIPT_DIR:-./}"
  printf 'PASS  hooks\n'
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
