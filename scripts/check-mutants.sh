#!/usr/bin/env bash
# script-kind: executable
# Purpose: Fail on a surviving or timed-out mutant (MUT-1 to MUT-3).
# Usage: check-mutants.sh [-h | --help] [--since REV]
# Requires: cargo cat git grep mkdir rm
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
readonly OUTPUT='target/mutants'
readonly -a DIFF=(--no-ext-diff --no-color --src-prefix=a/ --dst-prefix=b/)

source "${SCRIPT_DIR}runtime.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: check-mutants.sh [-h | --help] [--since REV]

Run cargo mutants over the whole workspace, which includes everything MUT-1
names. Run it through build.sh, which supplies the pinned Rust.

Options:
  --since REV  test only mutants in code changed since REV, committed or not

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Print the changes since a commit as a diff, including new files git does not track yet.
print_changes() {
  local since="${1:?commit required}"
  local names
  local path

  git diff "${DIFF[@]}" "${since}" --
  names="$(git ls-files --others --exclude-standard -- '*.rs')"
  while IFS= read -r path; do
    if [[ -f "${path}" ]]; then
      git diff "${DIFF[@]}" --no-index -- /dev/null "${path}" || log INFO "new file ${path}"
    fi
  done <<< "${names}"
}

# Print how many mutants ended one way.
print_count() {
  local outcome="${1:?outcome required}"
  local file="${OUTPUT}/mutants.out/${outcome}.txt"
  local count=0

  if [[ -f "${file}" ]]; then
    count="$(grep -c '' "${file}")" || count=0
  fi
  printf '%s\n' "${count}"
}

# Say what happened, and fail on anything but every mutant caught or unable to build.
report_result() {
  local passed="${1:?true or false required}"
  local caught
  local missed
  local timeout
  local unviable

  log INFO 'reading the result'
  caught="$(print_count caught)"
  missed="$(print_count missed)"
  timeout="$(print_count timeout)"
  unviable="$(print_count unviable)"
  printf 'note  mutants: %s caught, %s survived, %s timed out, %s unviable\n' \
    "${caught}" \
    "${missed}" \
    "${timeout}" \
    "${unviable}"
  if [[ "${passed}" != 'true' || "${missed}${timeout}" != '00' ]]; then
    printf 'FAIL  mutants survived or timed out, or the run failed\n'
    die 1 'mutation testing failed'
  fi
  if (( caught == 0 && unviable > 0 )); then
    die 1 'no mutant was caught, so the tests were not shown to work'
  fi
  if (( caught == 0 )); then
    printf 'note  mutants: there was nothing to test\n'
  fi
}

# Run cargo mutants over everything, or over the changes since a commit.
run_mutants() {
  local since="${1?commit or nothing required}"
  local -a scope=()
  local passed='true'

  log INFO 'testing mutants'
  if grep -rnE 'mutants::(skip|exclude)' crates; then
    die 1 'FAIL  a mutation exclusion needs a reason and a check (MUT-2); none is set up'
  fi
  rm -rf -- "${OUTPUT:?}"
  mkdir -p "${OUTPUT}"
  if [[ -n "${since}" ]]; then
    git rev-parse --verify --quiet "${since}^{commit}" > /dev/null || die 2 "no commit: ${since}"
    print_changes "${since}" > "${OUTPUT}/changes.diff"
    if [[ ! -s "${OUTPUT}/changes.diff" ]]; then
      printf 'note  mutants: no changes since %s, so nothing to test\n' "${since}"
      return 0
    fi
    scope=(--in-diff "${OUTPUT}/changes.diff")
  fi
  cargo mutants --no-config --workspace --cargo-arg=--locked --output "${OUTPUT}" \
    "${scope[@]}" || passed='false'
  report_result "${passed}"
}

# Script entry point.
main() {
  local since=''

  start_run_log "$@"

  while (( $# > 0 )); do
    case "${1}" in
      -h | --help)
        usage
        return 0
        ;;
      --since)
        (( $# >= 2 )) || die 2 '--since needs a value'
        since="${2}"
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
  require_commands cargo cat git grep mkdir rm

  (
    cd -- "${PROJECT_DIR}"
    run_mutants "${since}"
  )
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
