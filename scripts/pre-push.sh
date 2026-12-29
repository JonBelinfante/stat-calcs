#!/usr/bin/env bash
# script-kind: executable
# Purpose: Block a push unless the pushed commits pass every check, and never to main or a tag.
# Usage: pre-push.sh [-h | --help]
# Requires: cat git mktemp python3.13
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
readonly ZERO_PATTERN='^0+$'

source "${SCRIPT_DIR}runtime.sh"
source "${SCRIPT_DIR}hook.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: pre-push.sh [-h | --help]

Git runs this before each push, with the refs on standard input. It refuses a
push to main or a tag, a deletion and a push that is not a fast-forward. Then
it runs scripts/build.sh, with every mutant, on the newest commit of each ref
being pushed, and requires a saved passing verdict from both agents for every
commit not already on a remote. It does not call a model.

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Refuse one ref unless it only adds commits to a branch other than main.
check_ref() {
  local local_sha="${1:?local commit required}"
  local remote_ref="${2:?remote ref required}"
  local remote_sha="${3:?remote commit required}"

  [[ "${remote_ref}" == refs/heads/* ]] ||
    die 1 "push refused: ${remote_ref} is not a branch (tags are the owner's)"
  [[ "${remote_ref}" != 'refs/heads/main' ]] || die 1 'push refused: nothing is pushed to main'
  [[ ! "${local_sha}" =~ ${ZERO_PATTERN} ]] || die 1 "push refused: it deletes ${remote_ref}"
  if [[ ! "${remote_sha}" =~ ${ZERO_PATTERN} ]]; then
    git merge-base --is-ancestor "${remote_sha}" "${local_sha}" ||
      die 1 "push refused: not a fast-forward of ${remote_ref} (TRK-6)"
  fi
}

# Require the agents' saved pass for each commit the push would add (AGT-5).
require_verdicts() {
  local local_sha="${1:?local commit required}"
  local remote_sha="${2:?remote commit required}"
  local tree="${3:?checkout required}"
  local listing
  local -a added=()
  local -a range=("${local_sha}" --not --remotes)

  log INFO "looking for verdicts up to ${local_sha}"
  if [[ ! "${remote_sha}" =~ ${ZERO_PATTERN} ]]; then
    range+=("${remote_sha}")
  fi
  listing="$(git rev-list "${range[@]}")"
  if [[ -n "${listing}" ]]; then
    mapfile -t added <<< "${listing}"
  fi
  python3.13 -E -s -B "${tree}/scripts/verdict_check.py" pushed --repo "${tree}" "${added[@]}" ||
    die 1 'push refused: a commit has no saved passing verdict (AGT-5)'
}

# Read the refs Git gives, refuse any that may not be pushed, then check each commit.
check_push() {
  local repository
  local line
  local sha
  local -a fields=()
  local -a commits=()
  local -a remotes=()
  local folder
  local index

  log INFO 'reading the refs to push'
  while IFS= read -r line; do
    read -r -a fields <<< "${line}"
    check_ref "${fields[1]}" "${fields[2]}" "${fields[3]}"
    commits+=("${fields[1]}")
    remotes+=("${fields[3]}")
  done
  repository="$(git rev-parse --show-toplevel)"
  hook::unset_git_environment
  for index in "${!commits[@]}"; do
    sha="${commits[index]}"
    folder="$(mktemp -d "${TMPDIR%/}/hook.XXXXXX")"
    CLEANUP_PATHS+=("${folder}")
    hook::run_checks "${repository}" "${sha}" '' "${folder}"
    require_verdicts "${sha}" "${remotes[index]}" "${folder}/stat-calcs"
  done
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
  require_commands cat git mktemp python3.13

  check_push
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
