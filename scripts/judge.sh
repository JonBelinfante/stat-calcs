#!/usr/bin/env bash
# script-kind: executable
# Purpose: Check what is staged with the scripts, then with both agents (AGT-5, TOK-5).
# Usage: judge.sh [-h | --help] --message FILE
# Requires: cat git mktemp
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

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: judge.sh [-h | --help] --message FILE

Run before a commit, with the work staged and the commit message in FILE.
It checks out exactly what is staged, runs scripts/build.sh and the process
guardrails there, then both checking agents. A pass stages a record in
records/verdicts; commit then with: git commit -F FILE

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Run the scripts on what is staged, then the agents.
judge_staged() {
  local message="${1:?message file required}"
  local repository
  local candidate
  local folder
  local -a cmd=(python3.13 -E -s -B)

  log INFO 'judging what is staged'
  [[ -f "${message}" ]] || die 2 "there is no message file ${message}"
  repository="$(git rev-parse --show-toplevel)"
  hook::drop_staged_records
  candidate="$(hook::make_candidate)"
  folder="$(mktemp -d "${TMPDIR%/}/judge.XXXXXX")"
  CLEANUP_PATHS+=("${folder}")
  (
    hook::unset_git_environment
    hook::run_checks "${repository}" "${candidate}" 'HEAD~1' "${folder}"
  )
  cmd+=("${folder}/stat-calcs/scripts/judge.py" --repo "${repository}")
  cmd+=(--checkout "${folder}/stat-calcs" --message "${message}")
  "${cmd[@]}" || die 1 'the agents did not pass what is staged'
}

# Script entry point.
main() {
  local message=''

  start_run_log "$@"

  while (( $# > 0 )); do
    case "${1}" in
      -h | --help)
        usage
        return 0
        ;;
      --message)
        (( $# >= 2 )) || die 2 '--message needs a file'
        message="${2}"
        shift 2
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
  [[ -n "${message}" ]] || die 2 '--message is required (try --help)'
  require_commands cat git mktemp

  judge_staged "${message}"
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
