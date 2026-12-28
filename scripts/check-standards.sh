#!/usr/bin/env bash
# script-kind: executable
# Purpose: Run the standards checkers over every Python, bash and Markdown file (DEP-7).
# Usage: check-standards.sh [-h | --help]
# Requires: cat git python3.13
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit

# Environment: HOSTED_TOOLS, a folder of checker files, is set only on a GitHub
# runner, where there are no plugins. check-hosted-tools.sh checks those files.
readonly HOSTED_TOOLS="${HOSTED_TOOLS:-none}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."
readonly BASH_SHEBANG='^#!.*[/ ]bash([ ]|$)'
readonly PYTHON_SHEBANG='^#!.*[/ ]python[0-9.]*([ ]|$)'

source "${SCRIPT_DIR}runtime.sh"
source "${SCRIPT_DIR}standards.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: check-standards.sh [-h | --help]

Run the plugins' checkers over every Python, bash and Markdown file that git
tracks or would add. Any checker exit code other than 0 fails the run.

Environment:
  RUN_LOG_DIR   directory for this run's log file (default: temporary directory)
  HOSTED_TOOLS  folder of checker files to run where there are no plugins

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Print the language of one file, judged by its name or its first line.
print_language() {
  local path="${1:?path required}"
  local first=''

  IFS= read -r first < "${PROJECT_DIR}/${path}" || log INFO "no full first line: ${path}"
  if [[ "${path}" == *.md ]]; then
    printf 'markdown\n'
  elif [[ "${path}" == *.py || "${first}" =~ ${PYTHON_SHEBANG} ]]; then
    printf 'python\n'
  elif [[ "${path}" == *.sh || "${first}" =~ ${BASH_SHEBANG} ]]; then
    printf 'bash\n'
  else
    printf 'other\n'
  fi
}

# Print every file git tracks or would add, one per line.
list_files() {
  log INFO 'listing the files'
  git -C "${PROJECT_DIR}" -c core.quotePath=false ls-files --cached --others --exclude-standard
}

# Print the installed plugins, or nothing where the checkers come from a folder.
print_listing() {
  if [[ "${HOSTED_TOOLS}" == 'none' ]]; then
    standards::plugins
  fi
}

# Run one language's checker over its files; fail on any exit code other than 0.
run_checker() {
  local listing="${1?listing required}"
  local language="${2:?language required}"
  local entry
  local -a fields=()

  local -a files=("${@:3}")
  local checker="${HOSTED_TOOLS}/${language}check.pyz"

  log INFO "checking ${language}"
  if (( ${#files[@]} == 0 )); then
    printf '%s: 0 files\n' "${language}"
    return 0
  fi
  printf '%s: %d files\n' "${language}" "${#files[@]}"
  if [[ "${HOSTED_TOOLS}" == 'none' ]]; then
    entry="$(standards::entry "${listing}" "${language}-standard@${language}check")"
    [[ -n "${entry}" ]] || die 1 "plugin ${language}-standard is not installed"
    IFS='|' read -r -a fields <<< "${entry}"
    checker="${fields[3]}/bin/${language}check.pyz"
  fi
  python3.13 -I "${checker}" check --root . "${files[@]}"
}

# Run all three checkers, so that one run reports every language.
run_checkers() {
  local listing
  local names
  local path
  local kind
  local failed=0
  local -a python_files=()
  local -a bash_files=()
  local -a markdown_files=()

  log INFO 'sorting the files by language'
  names="$(list_files)"
  while IFS= read -r path; do
    [[ "${path}" != '"'* ]] || die 1 "file name cannot be checked: ${path}"
    if [[ ! -f "${PROJECT_DIR}/${path}" ]]; then
      continue
    fi
    kind="$(print_language "${path}")"
    case "${kind}" in
      python)
        python_files+=("${path}")
        ;;
      bash)
        bash_files+=("${path}")
        ;;
      markdown)
        markdown_files+=("${path}")
        ;;
      *)
        log INFO "no standard applies to ${path}"
        ;;
    esac
  done <<< "${names}"
  listing="$(print_listing)"
  run_checker "${listing}" python "${python_files[@]}" || failed=1
  run_checker "${listing}" bash "${bash_files[@]}" || failed=1
  run_checker "${listing}" markdown "${markdown_files[@]}" || failed=1
  (( failed == 0 )) || die 1 'a standards checker failed'
  printf 'PASS  standards\n'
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
  require_commands cat git python3.13

  (
    cd -- "${PROJECT_DIR}"
    run_checkers
  )
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
