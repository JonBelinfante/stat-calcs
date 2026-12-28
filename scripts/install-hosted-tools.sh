#!/usr/bin/env bash
# script-kind: executable
# Purpose: Install on a GitHub runner the tools that the hosted checks need (BLD-3).
# Usage: install-hosted-tools.sh [-h | --help] [--audit-only]
# Requires: brew cargo cat curl mkdir pipx rustup shasum tar
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit

# Environment: GITHUB_ACTIONS and GITHUB_PATH are set by a GitHub runner. HOSTED_TOOLS,
# the folder to install into, and where to fetch from, RELEASES (the standards checkers)
# and GITLEAKS, are set by the workflow. All but GITHUB_ACTIONS are required.
readonly GITHUB_ACTIONS="${GITHUB_ACTIONS:-false}"
readonly GITHUB_PATH="${GITHUB_PATH:-}"
readonly HOSTED_TOOLS="${HOSTED_TOOLS:-}"
readonly RELEASES="${RELEASES:-}"
readonly GITLEAKS="${GITLEAKS:-}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly CONFIG="${SCRIPT_DIR}../config/tools.yaml"
# The published SHA-256 of the gitleaks 8.30.1 archive for Apple silicon.
readonly GITLEAKS_SUM='b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5'
# DEV-6: the nightly that measures branches, as scripts/check-coverage.sh names it.
readonly NIGHTLY='nightly-2026-11-25'

source "${SCRIPT_DIR}runtime.sh"
source "${SCRIPT_DIR}toollist.sh"
source "${SCRIPT_DIR}checkers.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: install-hosted-tools.sh [-h | --help] [--audit-only]

On a GitHub runner, install Bash, Python, the Rust toolchains, the Cargo tools,
lizard, gitleaks and the standards checkers, the last two into HOSTED_TOOLS. It
refuses to run anywhere else.

Options:
  --audit-only  install Bash and cargo-audit only, for the scheduled audit

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Fail early if this is not a GitHub runner.
check_environment() {
  if [[ "${GITHUB_ACTIONS}" != 'true' ]]; then
    die 2 'this installs tools, so it runs in GitHub Actions only'
  fi
  if [[ -z "${GITHUB_PATH}" ]]; then
    die 2 'GITHUB_PATH must be set'
  fi
  if [[ -z "${HOSTED_TOOLS}" ]]; then
    die 2 'HOSTED_TOOLS must be set'
  fi
  if [[ -z "${RELEASES}" ]]; then
    die 2 'RELEASES must be set'
  fi
  if [[ -z "${GITLEAKS}" ]]; then
    die 2 'GITLEAKS must be set'
  fi
}

# Install one Cargo tool at its recorded version.
install_crate() {
  local name="${1:?name required}"
  local toolchain
  local version

  toolchain="$(toollist::value "${CONFIG}" rust-pinned)"
  version="$(toollist::value "${CONFIG}" "${name}")"
  cargo "+${toolchain}" install --locked "${name}@${version}"
}

# Fetch a file and stop unless it has the expected checksum.
fetch() {
  local address="${1:?address required}"
  local file="${2:?file required}"
  local expected="${3:?checksum required}"
  local actual

  curl --fail --silent --show-error --location --retry 3 --max-time 300 \
    --output "${file}" \
    "${address}"
  actual="$(shasum -a 256 "${file}")"
  [[ "${actual%% *}" == "${expected}" ]] || die 1 "wrong checksum: ${address}"
}

# Install the Rust toolchains and Cargo tools.
install_rust() {
  local pinned
  local name

  log INFO 'installing Rust'
  pinned="$(toollist::value "${CONFIG}" rust-pinned)"
  rustup toolchain install "${pinned}" \
    --profile minimal \
    --component rustfmt,clippy,llvm-tools-preview
  rustup toolchain install "${NIGHTLY}" --profile minimal --component llvm-tools-preview
  for name in cargo-audit cargo-deny cargo-llvm-cov cargo-mutants; do
    install_crate "${name}"
  done
}

# Install lizard, gitleaks and the checkers.
install_checkers() {
  local version
  local row
  local rows
  local -a fields=()

  log INFO 'installing the other checks'
  version="$(toollist::value "${CONFIG}" lizard)"
  pipx install "lizard==${version}"
  version="$(toollist::value "${CONFIG}" gitleaks)"
  fetch "${GITLEAKS}/v${version}/gitleaks_${version}_darwin_arm64.tar.gz" \
    "${HOSTED_TOOLS}/gitleaks.tar.gz" \
    "${GITLEAKS_SUM}"
  tar -xzf "${HOSTED_TOOLS}/gitleaks.tar.gz" -C "${HOSTED_TOOLS}" gitleaks
  printf '%s\n' "${HOSTED_TOOLS}" >> "${GITHUB_PATH}"
  rows="$(checkers::list)"
  while IFS= read -r row; do
    read -r -a fields <<< "${row}"
    [[ "${fields[3]}" != 'md' ]] || fields[3]="markdown-v${fields[1]}"
    fetch "${RELEASES}/download/${fields[3]}/${fields[0]}check.pyz" \
      "${HOSTED_TOOLS}/${fields[0]}check.pyz" \
      "${fields[2]}"
  done <<< "${rows}"
}

# Install what the chosen job needs.
install_tools() {
  local audit_only="${1:?true or false required}"
  local toolchain

  log INFO 'installing the tools'
  mkdir -p "${HOSTED_TOOLS}"
  if [[ "${audit_only}" == 'true' ]]; then
    toolchain="$(toollist::value "${CONFIG}" rust-pinned)"
    rustup toolchain install "${toolchain}" --profile minimal
    install_crate cargo-audit
    return 0
  fi
  brew install python@3.13
  install_rust
  install_checkers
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
  check_environment
  require_commands brew cargo cat curl mkdir pipx rustup shasum tar

  install_tools "${audit_only}"
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
