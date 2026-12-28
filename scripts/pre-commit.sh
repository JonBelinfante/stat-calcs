#!/usr/bin/env bash
# script-kind: executable
# Purpose: Block a commit unless what is being committed passes the checks (BLD-2, MUT-3).
# Usage: pre-commit.sh [-h | --help]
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
Usage: pre-commit.sh [-h | --help]

Git runs this before each commit. It checks out exactly what is staged into a
scratch folder and runs scripts/build.sh there, testing the mutants in the
changed code. Unstaged and untracked content is not part of that check. It
refuses a commit on main.

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Make a commit, on no branch, holding what is staged, with the parents it will have.
make_candidate() {
  local tree
  local merge_file
  local parent
  local -a cmd=(git -c user.name=hook -c user.email=hook@example.invalid commit-tree)

  log INFO 'recording what is staged'
  tree="$(git write-tree)"
  cmd+=("${tree}" -m candidate -p HEAD)
  merge_file="$(git rev-parse --git-path MERGE_HEAD)"
  if [[ -f "${merge_file}" ]]; then
    while IFS= read -r parent; do
      cmd+=(-p "${parent}")
    done < "${merge_file}"
  fi
  "${cmd[@]}"
}

# Refuse main, then check what is staged.
run_staged_checks() {
  local repository
  local branch
  local candidate
  local folder

  repository="$(git rev-parse --show-toplevel)"
  branch="$(git symbolic-ref --quiet --short HEAD)" || branch='detached'
  [[ "${branch}" != 'main' ]] || die 1 'commit refused: work is on a feature branch (BLD-2)'
  candidate="$(make_candidate)"
  hook::unset_git_environment
  folder="$(mktemp -d "${TMPDIR%/}/hook.XXXXXX")"
  CLEANUP_PATHS+=("${folder}")
  hook::run_checks "${repository}" "${candidate}" 'HEAD~1' "${folder}"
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
  require_commands cat git mktemp

  run_staged_checks
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
