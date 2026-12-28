#!/usr/bin/env bash
# script-kind: executable
# Purpose: Translate the core afresh, build its proofs and audit them (BLD-1, GRD-6).
# Usage: check-proofs.sh [-h | --help] [--update]
# Requires: cat find grep
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit
export LC_COLLATE=C

# Environment: AENEAS_PATH, a built Aeneas checkout or an unpacked release of it, defaults
# to ../aeneas. PROOF_CACHE, where third-party Lean packages are kept, defaults to
# target/proof-cache. Both are from the repository root unless absolute. RUN_LOG_DIR
# defaults to the temporary directory.
readonly AENEAS_PATH="${AENEAS_PATH:-../aeneas}"
readonly PROOF_CACHE="${PROOF_CACHE:-target/proof-cache}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."
readonly CONFIG='config/tools.yaml'
readonly TRANSLATION='proofs/StatsCore/Translated.lean'

source "${SCRIPT_DIR}runtime.sh"
source "${SCRIPT_DIR}toollist.sh"
source "${SCRIPT_DIR}proof-pins.sh"
source "${SCRIPT_DIR}proof-translate.sh"
source "${SCRIPT_DIR}proof-build.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: check-proofs.sh [-h | --help] [--update]

Check the pins, translate crates/stats-core with Charon and Aeneas, and fail if the
result is not proofs/StatsCore/Translated.lean. Then build every proof from fresh and
audit it: no sorry, admit or added axiom, and each declaration rechecked by the kernel.

Options:
  --update  replace the committed translation with the new one, then carry on

Environment:
  AENEAS_PATH  built Aeneas checkout or unpacked release (default: ../aeneas)
  PROOF_CACHE  cache of third-party Lean packages (default: target/proof-cache)
  RUN_LOG_DIR  directory for this run's log file (default: temporary directory)

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Stop on a proof file that says it is unfinished or assumes something, or a Lean file
# that would be neither built nor audited.
check_sources() {
  local stray

  log INFO 'reading the proof files'
  if grep -rnwE 'sorry|admit|axiom' proofs/StatsCore; then
    die 1 'FAIL  a proof file has sorry, admit or axiom (GRD-6)'
  fi
  stray="$(find proofs -name '*.lean' ! -path 'proofs/StatsCore/*' ! -path proofs/Audit.lean)"
  [[ -z "${stray}" ]] || die 1 "FAIL  Lean files outside proofs/StatsCore: ${stray}"
}

# Run the whole check from the repository root.
run_proofs() {
  local update="${1:?true or false required}"
  local folder="${AENEAS_PATH}"
  local cache="${PROOF_CACHE}"
  local aeneas
  local charon
  local store
  local key

  [[ "${folder}" == /* ]] || folder="${PWD}/${folder}"
  [[ "${cache}" == /* ]] || cache="${PWD}/${cache}"
  proof_pins::check_project "${CONFIG}"
  check_sources
  aeneas="$(proof_pins::program "${folder}" aeneas)"
  charon="$(proof_pins::program "${folder}" charon)"
  proof_pins::require_programs "${CONFIG}" "${aeneas}" "${charon}"
  proof_translate::run "${aeneas}" "${charon}" "${PWD}/target/proofs/translation"
  proof_translate::settle target/proofs/translation/lean/StatsCore.lean \
    "${TRANSLATION}" \
    "${update}"
  key="$(proof_build::key)"
  store="${cache}/${key}"
  proof_build::prepare target/proofs/project "${store}"
  proof_build::fetch target/proofs/project "${store}"
  proof_build::verify_packages "${store}"
  proof_build::build target/proofs/project "${store}"
  proof_build::audit target/proofs/project "${store}"
  printf 'PASS  proofs\n'
}

# Script entry point.
main() {
  local update='false'

  start_run_log "$@"

  while (( $# > 0 )); do
    case "${1}" in
      -h | --help)
        usage
        return 0
        ;;
      --update)
        update='true'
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
  require_commands cat find grep

  (
    cd -- "${PROJECT_DIR}"
    run_proofs "${update}"
  )
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
