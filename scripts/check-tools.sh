#!/usr/bin/env bash
# script-kind: executable
# Purpose: Confirm the standards plugins, their checksums and every tool version (DEP-6, DEP-9).
# Usage: check-tools.sh [-h | --help] [--config FILE]
# Requires: cat elan git python3.13 rustup shasum
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit

# Environment: HOME is required. DSC_PARENT, the folder holding dsc, defaults to HOME.
# AENEAS_PATH, from the repository root unless absolute, defaults to ../aeneas.
# RUN_LOG_DIR defaults to the temporary directory.
readonly HOME="${HOME:-}"
readonly DSC_PARENT="${DSC_PARENT:-${HOME}}"
readonly AENEAS_PATH="${AENEAS_PATH:-../aeneas}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."
readonly VERSION_PATTERN='[0-9]+(\.[0-9]+)+(-[0-9A-Za-z.]+)?'
# The tools DEP-9 names, kept here so that removing a config entry fails.
readonly -a REQUIRED_TOOLS=(
  git gh bash python claude rustup rust-pinned rust-stable rust-nightly cargo-llvm-cov
  cargo-mutants cargo-fuzz cargo-audit cargo-deny lizard elan opam aeneas-commit charon-commit
  lean maxima samply mkcert testssl gitleaks prometheus grafana)

source "${SCRIPT_DIR}runtime.sh"
source "${SCRIPT_DIR}standards.sh"
source "${SCRIPT_DIR}toollist.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: check-tools.sh [-h | --help] [--config FILE]

Confirm the plugins, checker checksums and tool versions. Change nothing.

Options:
  --config FILE  recorded versions (default: config/tools.yaml)
Environment:
  DSC_PARENT     folder holding the dsc clone of the checkers (default: HOME)
  AENEAS_PATH    built Aeneas checkout (default: ../aeneas from the repository)
  RUN_LOG_DIR    directory for this run's log file (default: temporary directory)

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Fail early if a required environment value is missing.
check_environment() {
  if [[ -z "${HOME}" ]]; then
    die 2 'HOME must be set'
  fi
  if [[ -z "${DSC_PARENT}" ]]; then
    die 2 'DSC_PARENT must not be empty'
  fi
}

# Compare the version a command prints with the recorded one.
match_tool() {
  local config="${1:?file required}"
  local name="${2:?name required}"
  local -a cmd=("${@:3}")
  local output
  local found=''

  if ! command -v "${cmd[0]}" > /dev/null; then
    toollist::failure "${name} is not installed (no ${cmd[0]} command)"
    return 0
  fi
  output="$(env RUSTUP_AUTO_INSTALL=0 "${cmd[@]}" 2>&1)" || output=''
  if [[ "${output}" =~ ${VERSION_PATTERN} ]]; then
    found="${BASH_REMATCH[0]}"
  fi
  toollist::match "${config}" "${name}" "${found}"
}

# Compare every tool that reports its own version.
match_tools() {
  local config="${1:?file required}"
  local name

  log INFO 'checking tool versions'
  for name in git gh bash claude rustup elan opam maxima samply lizard mkcert; do
    match_tool "${config}" "${name}" "${name}" --version
  done
  for name in cargo-llvm-cov cargo-mutants cargo-fuzz cargo-audit cargo-deny; do
    match_tool "${config}" "${name}" "${name}" "${name#cargo-}" --version
  done
  match_tool "${config}" python python3.13 --version
  match_tool "${config}" testssl testssl.sh --version
  match_tool "${config}" gitleaks gitleaks version
  match_tool "${config}" prometheus prometheus --version
  match_tool "${config}" grafana grafana --version
}

# Report an old Python.
match_minimums() {
  local query='import sys; sys.exit(sys.version_info < (3, 12))'

  log INFO 'checking the minimum Python version'
  python3.13 -I -c "${query}" || toollist::failure 'Python 3.12 or later is required'
}

# Compare one Rust toolchain's compiler with the recorded one.
match_toolchain() {
  local config="${1:?file required}"
  local name="${2:?name required}"
  local toolchain="${3:?toolchain required}"
  local -a cmd=()
  local compiler
  local found

  log INFO "checking the ${toolchain} compiler"
  compiler="$(env RUSTUP_AUTO_INSTALL=0 rustup which --toolchain "${toolchain}" rustc 2>&1)" ||
    compiler='false'
  cmd=("${compiler}" --version)
  found="$("${cmd[@]}" 2>&1)" || found=''
  toollist::match "${config}" "${name}" "${found}"
}

# Compare the Rust toolchains, including the one the project pins.
match_rust() {
  local config="${1:?file required}"
  local pinned
  local text

  log INFO 'checking the Rust toolchains'
  match_toolchain "${config}" rust-stable stable
  match_toolchain "${config}" rust-nightly nightly
  pinned="$(toollist::value "${config}" rust-pinned)"
  text="$(< "${PROJECT_DIR}/rust-toolchain.toml")"
  [[ "${text}" == *"channel = \"${pinned}\""* ]] ||
    toollist::failure "rust-toolchain.toml does not pin the recorded ${pinned:-version}"
  env RUSTUP_AUTO_INSTALL=0 rustup which --toolchain "${pinned:-none}" cargo > /dev/null 2>&1 ||
    toollist::failure "Rust ${pinned:-pinned toolchain} is not installed"
}

# Compare the Aeneas, Charon and Lean versions that are installed (BLD-5).
match_proof_tools() {
  local config="${1:?file required}"
  local found
  local line
  local lean
  local pin=''

  local aeneas="${AENEAS_PATH}"

  log INFO 'checking the proof tools'
  if [[ "${aeneas}" != /* ]]; then
    aeneas="${PROJECT_DIR}/${aeneas}"
  fi
  found="$(git -C "${aeneas}" rev-parse HEAD 2>&1)" || found=''
  toollist::match "${config}" aeneas-commit "${found}"
  while IFS= read -r line || [[ -n "${line}" ]]; do
    [[ "${line}" == '#'* ]] || pin="${line}"
  done < "${aeneas}/charon-pin"
  toollist::match "${config}" charon-commit "${pin}"
  found="$(git -C "${aeneas}/charon" rev-parse HEAD 2>&1)" || found=''
  toollist::match "${config}" charon-commit "${found}"
  toollist::match "${config}" lean "$(< "${aeneas}/backends/lean/lean-toolchain")"
  lean="$(toollist::value "${config}" lean)"
  found="$(elan toolchain list 2>&1)" || found=''
  [[ $'\n'"${found}" == *$'\n'"${lean:-none}"* ]] ||
    toollist::failure 'the recorded Lean toolchain is not installed'
  [[ -x "${aeneas}/bin/aeneas" ]] || toollist::failure 'Aeneas is not built'
  [[ -x "${aeneas}/charon/bin/charon" ]] || toollist::failure 'Charon is not built'
}

# Report a checker file that is missing or differs from the published checksum (DEP-6).
match_checksum() {
  local file="${1:?file required}"
  local expected="${2:?checksum required}"
  local actual

  actual="$(shasum -a 256 "${file}" 2>&1)" || actual=''
  [[ "${actual%% *}" == "${expected}" ]] ||
    toollist::failure "checksum of ${file} is not the published one"
}

# Confirm one standards plugin: installed, enabled, at its version, with the published checker.
match_plugin() {
  local listing="${1?listing required}"
  local language="${2:?language required}"
  local version="${3:?version required}"
  local checksum="${4:?checksum required}"
  local plugin="${language}-standard@${language}check"
  local file="${language}check.pyz"
  local entry
  local -a fields=()

  entry="$(standards::entry "${listing}" "${plugin}")"
  if [[ -z "${entry}" ]]; then
    toollist::failure "plugin ${plugin} is not installed"
    return 0
  fi
  IFS='|' read -r -a fields <<< "${entry}"
  [[ "${fields[1]}" == "${version}" ]] ||
    toollist::failure "plugin ${plugin} is ${fields[1]}, but ${version} is required"
  [[ "${fields[2]}" == 'True' ]] || toollist::failure "plugin ${plugin} is not enabled"
  match_checksum "${fields[3]}/bin/${file}" "${checksum}"
  [[ "${fields[4]}" == '-' ]] || match_checksum "${fields[4]}/bin/${file}" "${checksum}"
}

# Confirm the three plugins of DEP-5 and the checkers built from their release tags (DEP-8).
match_standards() {
  local dsc="${1:?directory required}"
  local listing
  local row
  local -a fields=()

  log INFO 'checking the standards plugins'
  listing="$(standards::plugins)" || listing=''
  for row in \
    'python 1.1.0 eaa5c3b7d330fea2fde543739ca5eae36a562c7bac44e252f0813700b1a36014' \
    'bash 1.2.0 cf6ee3a822232b5f069886c5be475af1a9f4663cdd88c19620ad5c672d031012' \
    'markdown 0.4.0 02eab53b7865d0172a7d5f1b5a674fcdf8f342b62e498ed10bdc2f84956c92ab'; do
    read -r -a fields <<< "${row}"
    match_plugin "${listing}" "${fields[@]}"
    match_checksum "${dsc}/${fields[0]}/dist/${fields[0]}check.pyz" "${fields[2]}"
  done
}

# Run every check, printing one line for each difference and nothing else.
run_checks() {
  local config="${1:?file required}"

  log INFO 'running the set-up checks'
  toollist::names "${config}" "${REQUIRED_TOOLS[@]}"
  match_standards "${DSC_PARENT}/dsc"
  match_minimums
  match_tools "${config}"
  match_rust "${config}"
  match_proof_tools "${config}"
}

# Report every difference and give one result.
compare_setup() {
  log INFO 'comparing the set-up'
  local config="${1:?file required}"
  local differences

  [[ -f "${config}" ]] || die 2 "there is no tool list: ${config}"
  differences="$(run_checks "${config}")"
  if [[ -n "${differences}" ]]; then
    printf '%s\n' "${differences}"
    die 1 'the set-up check failed'
  fi
  printf 'PASS  set-up: plugins, checksums and tool versions\n'
}

# Script entry point.
main() {
  local config="${PROJECT_DIR}/config/tools.yaml"

  start_run_log "$@"

  while (( $# > 0 )); do
    case "${1}" in
      -h | --help)
        usage
        return 0
        ;;
      --config)
        (( $# >= 2 )) || die 2 '--config needs a value'
        config="${2}"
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
  check_environment
  require_commands cat elan git python3.13 rustup shasum

  compare_setup "${config}"
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
