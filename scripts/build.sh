#!/usr/bin/env bash
# script-kind: executable
# Purpose: Build, check and prove everything with one command (BLD-1, QUA-2).
# Usage: build.sh [-h | --help] [--mutants-since REV]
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
# HOSTED_TOOLS is set only on a GitHub runner (LOC-7); it is refused anywhere else.
readonly PATH="${PATH:-}"
readonly GITHUB_ACTIONS="${GITHUB_ACTIONS:-false}"
readonly HOSTED_TOOLS="${HOSTED_TOOLS:-none}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."
readonly LOG_DIR='target/build-logs'
readonly CHANNEL_PATTERN='channel = "([0-9.]+)"'
readonly FAILURE_PATTERN='FAIL|ERROR|error|panicked|BSH-|MD-|PY-|does not conform|^Diff in'
readonly GATE_PATTERN='MISSED|TIMEOUT|RUSTSEC|rejected|Finding'

source "${SCRIPT_DIR}runtime.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: build.sh [-h | --help] [--mutants-since REV]

Run, in order: set-up check, standards checks, secret scan, command guard,
verdict record, Git hook and process guardrail tests, dependency audit and licences, complexity, format, lint, build, tests,
coverage, mutation tests, proofs and documentation. Stop at the first failure. Full
logs are in target/build-logs.

Options:
  --mutants-since REV  test only mutants in code changed since REV (for a
                       commit); without it every mutant is tested (for a push)

Environment:
  RUN_LOG_DIR   directory for this run's log file (default: temporary directory)
  HOSTED_TOOLS  in GitHub Actions only (LOC-7): check what the runner installed
                instead of the whole set-up, with the checkers in this folder
  AENEAS_PATH, PROOF_CACHE  where the proofs step finds Aeneas and keeps the
                third-party Lean packages (see check-proofs.sh --help)

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Fail early if a required environment value is missing.
check_environment() {
  if [[ -z "${PATH}" ]]; then
    die 2 'PATH must be set'
  fi
  if [[ "${HOSTED_TOOLS}" != 'none' && "${GITHUB_ACTIONS}" != 'true' ]]; then
    die 2 'HOSTED_TOOLS is for GitHub Actions only'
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
  local pattern="${FAILURE_PATTERN}|${GATE_PATTERN}"

  log INFO "step ${name}"
  if "${cmd[@]}" > "${file}" 2>&1; then
    printf 'ok    %s\n' "${name}"
    # What a check could not look at yet is said here, not left in the log.
    grep '^note ' "${file}" || log INFO "no notes from ${name}"
    return 0
  fi
  found="$(grep -m 15 -E "${pattern}" "${file}")" || found="$(tail -n 15 "${file}")"
  printf '%s\n' "${found}"
  printf 'FAIL  build stopped at step %s; full log: %s\n' "${name}" "${file}"
  die 1 "step ${name} failed"
}

# Run the Cargo steps and the checks that need the pinned toolchain.
run_cargo_steps() {
  local since="${1?commit or nothing required}"
  local tools="${2:?toolchain folder required}"
  local -a pinned=("${@:3}")
  local -a cargo=("${pinned[@]}" "${tools}/cargo")
  local -a mutants=("${pinned[@]}" "${BASH}" scripts/check-mutants.sh)

  log INFO 'running the Cargo steps'
  if [[ -n "${since}" ]]; then
    mutants+=(--since "${since}")
  fi
  # Before lint, which would stop first on a lock file that --locked rejects.
  run_step dependencies "${pinned[@]}" "${BASH}" scripts/check-dependencies.sh
  run_step complexity "${BASH}" scripts/check-complexity.sh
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
  run_step coverage "${pinned[@]}" "${BASH}" scripts/check-coverage.sh
  run_step mutants "${mutants[@]}"
  # Not in the pinned environment: Charon runs its own Rust nightly.
  run_step proofs "${BASH}" scripts/check-proofs.sh
  run_step docs "${cargo[@]}" doc --workspace --locked --no-deps
  printf 'PASS  build\n'
}

# Run the steps that need no Rust: set-up, standards, secrets, guard and hooks.
run_first_steps() {
  local set_up='scripts/check-tools.sh'

  log INFO 'running the first steps'
  if [[ "${HOSTED_TOOLS}" != 'none' ]]; then
    set_up='scripts/check-hosted-tools.sh'
  fi
  run_step set-up "${BASH}" "${set_up}"
  run_step standards "${BASH}" scripts/check-standards.sh
  run_step secrets "${BASH}" scripts/check-secrets.sh
  run_step guard python3.13 -E -s -B scripts/check_guard.py
  run_step verdicts python3.13 -E -s -B scripts/check_verdict_cases.py
  run_step hooks "${BASH}" scripts/test-hooks.sh
  # Planted breaches only. The hooks check the real history (see hook.sh).
  run_step process python3.13 -E -s -B scripts/check_process_cases.py
}

# Run every step in order, with the pinned toolchain whatever else is on PATH.
run_steps() {
  local since="${1?commit or nothing required}"
  local text
  local channel
  local tools
  local name
  local -a pinned=(env)

  log INFO 'running the steps'
  text="$(< rust-toolchain.toml)"
  [[ "${text}" =~ ${CHANNEL_PATTERN} ]] || die 2 'rust-toolchain.toml pins no version'
  channel="${BASH_REMATCH[1]}"
  run_first_steps
  tools="$(print_toolchain_dir "${channel}")"
  # These could swap the compiler or switch lints off.
  for name in RUSTC RUSTDOC RUSTFLAGS CARGO_ENCODED_RUSTFLAGS CARGO_ENCODED_RUSTDOCFLAGS \
    RUSTC_WRAPPER RUSTC_WORKSPACE_WRAPPER CARGO_BUILD_RUSTC CARGO_BUILD_RUSTFLAGS \
    CARGO_BUILD_RUSTC_WRAPPER CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER CLIPPY_CONF_DIR; do
    pinned+=(-u "${name}")
  done
  pinned+=("PATH=${tools}:${PATH}" "RUSTUP_TOOLCHAIN=${channel}" RUSTUP_AUTO_INSTALL=0)
  pinned+=('RUSTDOCFLAGS=-D warnings')
  run_cargo_steps "${since}" "${tools}" "${pinned[@]}"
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
      --mutants-since)
        (( $# >= 2 )) || die 2 '--mutants-since needs a value'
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
  check_environment
  require_commands cat grep mkdir rustup tail

  (
    cd -- "${PROJECT_DIR}"
    mkdir -p "${LOG_DIR}"
    run_steps "${since}"
  )
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
