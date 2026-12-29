#!/usr/bin/env bash
# script-kind: executable
# Purpose: Block a commit whose message is not the one the agents judged (AGT-5).
# Usage: commit-msg.sh [-h | --help] --message FILE
# Requires: cat python3.13
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"

source "${SCRIPT_DIR}runtime.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: commit-msg.sh [-h | --help] --message FILE

The commit-msg hook runs this with the file holding the message. It requires the
staged verdict record to have judged that message, as git stripspace
leaves it, and the staged content.

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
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
  require_commands cat python3.13

  python3.13 -E -s -B "${SCRIPT_DIR:-./}verdict_check.py" message --repo . "${message}" ||
    die 1 'commit refused: no verdict record for this content and message'
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
