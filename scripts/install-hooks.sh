#!/usr/bin/env bash
# script-kind: executable
# Purpose: Make this clone run the Git hooks in scripts (BLD-2).
# Usage: install-hooks.sh [-h | --help]
# Requires: cat chmod git mkdir
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."

source "${SCRIPT_DIR}runtime.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: install-hooks.sh [-h | --help]

Write pre-commit, commit-msg and pre-push hooks under .git that run the script
of the same name in scripts, and set core.hooksPath of this clone to their folder.

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Write the hooks and point Git at them.
install_hooks() {
  local name
  local common
  local folder
  local words

  log INFO 'installing the hooks'
  common="$(git -C "${PROJECT_DIR}" rev-parse --path-format=absolute --git-common-dir)"
  folder="${common}/stat-hooks"
  mkdir -p "${folder}"
  for name in pre-commit commit-msg pre-push; do
    # The hook Git runs only hands over to the committed script of the same name. Only
    # commit-msg passes on what Git gives it: the file holding the message.
    words=''
    [[ "${name}" != 'commit-msg' ]] || words=' --message "$@"'
    printf '%s\n' '#!/bin/sh' \
      "exec bash \"\$(git rev-parse --show-toplevel)/scripts/${name}.sh\"${words}" \
      > "${folder}/${name}"
    chmod +x "${folder}/${name}"
  done
  git -C "${PROJECT_DIR}" config core.hooksPath "${folder}"
  printf 'PASS  hooks installed: core.hooksPath is %s\n' "${folder}"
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
  require_commands cat chmod git mkdir

  install_hooks
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
