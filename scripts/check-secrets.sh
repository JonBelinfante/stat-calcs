#!/usr/bin/env bash
# script-kind: executable
# Purpose: Fail on a key, certificate or secret in the files or the Git history (OSS-3).
# Usage: check-secrets.sh [-h | --help]
# Requires: cat cp git gitleaks grep mkdir mktemp
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit
export LC_COLLATE=C

# Environment: TMPDIR defaults to /tmp.
readonly TMPDIR="${TMPDIR:-/tmp}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."
# gitleaks must use our rules only, and no comment in a file may allow a secret.
readonly KEY_NAME='\.(pem|key|p12|pfx|der|crt|cer|csr|jks|keystore)$'
readonly -a SCAN=(--no-banner --redact --verbose --ignore-gitleaks-allow)

source "${SCRIPT_DIR}runtime.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: check-secrets.sh [-h | --help]

Scan every file git tracks or would add, and every commit on every ref, with
gitleaks and config/gitleaks.toml. Also reject key and certificate file names.

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Print every file git tracks or would add, one per line.
list_files() {
  git -c core.quotePath=false ls-files --cached --others --exclude-standard
}

# Reject a file name, now or in any commit, that is that of a key or certificate.
check_names() {
  local current
  local past
  local found

  log INFO 'checking file names'
  current="$(list_files)"
  past="$(git -c core.quotePath=false log --all -m --name-only --format=)"
  if found="$(grep -iE "${KEY_NAME}" <<< "${current}"$'\n'"${past}")"; then
    printf 'FAIL  key or certificate file: %s\n' "${found}"
    die 1 'a key or certificate file is in the files or the history'
  fi
}

# Scan a copy of the files, so that ignored build output is left out.
scan_files() {
  local copy="${1:?folder required}"
  local names
  local path
  local target

  log INFO 'scanning the files'
  names="$(list_files)"
  while IFS= read -r path; do
    if [[ -f "${path}" ]]; then
      target="${copy}/${path}"
      mkdir -p "${target%/*}"
      cp -- "${path}" "${target}"
    fi
  done <<< "${names}"
  gitleaks dir "${SCAN[@]}" --config "${PWD}/config/gitleaks.toml" "${copy}" ||
    die 1 'a secret was found in the files'
}

# Scan the whole history, after making sure that it is all here.
scan_history() {
  local shallow
  local commits

  log INFO 'scanning the history'
  shallow="$(git rev-parse --is-shallow-repository)"
  [[ "${shallow}" == 'false' ]] || die 1 'the clone is shallow, so the history cannot be scanned'
  [[ ! -e .gitleaksignore ]] || die 1 '.gitleaksignore would hide findings'
  commits="$(git rev-list --all --count)"
  (( commits > 0 )) || die 1 'there is no history to scan'
  gitleaks git "${SCAN[@]}" --config "${PWD}/config/gitleaks.toml" --log-opts='--all -m' . ||
    die 1 'a secret was found in the history'
  printf 'note  secrets: files and %s commits scanned\n' "${commits}"
}

# Run every part of the scan.
run_scan() {
  local copy="${1:?folder required}"

  check_names
  scan_history
  scan_files "${copy}"
}

# Script entry point.
main() {
  local copy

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
  require_commands cat cp git gitleaks grep mkdir mktemp

  copy="$(mktemp -d "${TMPDIR%/}/secrets.XXXXXX")"
  CLEANUP_PATHS+=("${copy}")
  (
    cd -- "${PROJECT_DIR}"
    run_scan "${copy}"
  )
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
