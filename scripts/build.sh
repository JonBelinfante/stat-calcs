#!/usr/bin/env bash
# script-kind: executable
# Purpose: Build and check everything with one command and give one result (BLD-1, QUA-2).
# Usage: build.sh [-h | --help]
# Requires: cat grep mkdir rustup tail
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit
export LC_COLLATE=C

# Environment: PATH is required. RUN_LOG_DIR defaults to the temporary directory.
readonly PATH="${PATH:-}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."
readonly LOG_DIR='target/build-logs'
readonly CHANNEL_PATTERN='channel = "([0-9.]+)"'
readonly FAILURE_PATTERN='FAIL|ERROR|error|panicked|BSH-|MD-|PY-|does not conform|^Diff in'

source "${SCRIPT_DIR}runtime.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: build.sh [-h | --help]

Run, in order: set-up check, standards checks, format, lint, build, tests and
documentation. Stop at the first failure. Full logs are in target/build-logs.

Environment:
  RUN_LOG_DIR  directory for this run's log file (default: temporary directory)

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Fail early if a required environment value is missing.
check_environment() {
  if [[ -z "${PATH}" ]]; then
    die 2 'PATH must be set'
  fi
}

# Print the folder of the pinned rustup toolchain's programs (DEP-3).
print_toolchain_dir() {
  local channel="${1:?channel required}"
  local cargo_path

  log INFO "finding Rust ${channel}"
  cargo_path="$(env RUSTUP_AUTO_INSTALL=0 rustup which --toolchain "${channel}" cargo)" ||
    die 1 "Rust ${channel} is not installed"
  printf '%s\n' "${cargo_path%/cargo}"
}

# Run one step; on failure show its first failure lines and stop.
run_step() {
  local name="${1:?step name required}"
  local file="${LOG_DIR}/${1:?step name required}.log"
  local -a cmd=("${@:2}")
  local found

  log INFO "step ${name}"
  if "${cmd[@]}" > "${file}" 2>&1; then
    printf 'ok    %s\n' "${name}"
    return 0
  fi
  found="$(grep -m 15 -E "${FAILURE_PATTERN}" "${file}")" || found="$(tail -n 15 "${file}")"
  printf '%s\n' "${found}"
  printf 'FAIL  build stopped at step %s; full log: %s\n' "${name}" "${file}"
  die 1 "step ${name} failed"
}

# Run every step in order, with the pinned toolchain whatever else is on PATH.
run_steps() {
  local text
  local channel
  local tools
  local name
  local -a cargo=(env)

  log INFO 'running the steps'
  text="$(< rust-toolchain.toml)"
  [[ "${text}" =~ ${CHANNEL_PATTERN} ]] || die 2 'rust-toolchain.toml pins no version'
  channel="${BASH_REMATCH[1]}"
  run_step set-up "${BASH}" scripts/check-tools.sh
  run_step standards "${BASH}" scripts/check-standards.sh
  tools="$(print_toolchain_dir "${channel}")"
  # These could swap the compiler or switch lints off.
  for name in RUSTC RUSTDOC RUSTFLAGS CARGO_ENCODED_RUSTFLAGS CARGO_ENCODED_RUSTDOCFLAGS \
    RUSTC_WRAPPER RUSTC_WORKSPACE_WRAPPER CARGO_BUILD_RUSTC CARGO_BUILD_RUSTFLAGS \
    CARGO_BUILD_RUSTC_WRAPPER CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER CLIPPY_CONF_DIR; do
    cargo+=(-u "${name}")
  done
  cargo+=("PATH=${tools}:${PATH}" "RUSTUP_TOOLCHAIN=${channel}" RUSTUP_AUTO_INSTALL=0)
  cargo+=('RUSTDOCFLAGS=-D warnings' "${tools}/cargo")
  run_step format "${cargo[@]}" fmt --all --check
  # QUA-3: forbid, so that no allow attribute and no crate's own settings can switch these off.
  # clippy.toml still exempts tests.
  run_step lint "${cargo[@]}" clippy --workspace --locked --all-targets -- -D warnings \
    -F unsafe_code \
    -F clippy::unwrap_used \
    -F clippy::expect_used \
    -F clippy::panic
  run_step build "${cargo[@]}" build --workspace --locked --all-targets
  run_step test "${cargo[@]}" test --workspace --locked
  run_step docs "${cargo[@]}" doc --workspace --locked --no-deps
  printf 'PASS  build\n'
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
  check_environment
  require_commands cat grep mkdir rustup tail

  (
    cd -- "${PROJECT_DIR}"
    mkdir -p "${LOG_DIR}"
    run_steps
  )
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
