#!/usr/bin/env bash
# script-kind: executable
# Purpose: Show that each breach the build must catch stops scripts/build.sh.
# Usage: test-checks.sh [-h | --help]
# Requires: cat chmod claude cp mkdir mktemp python3.13
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit
shopt -s nullglob

# Environment: HOME and PATH are required. TMPDIR defaults to /tmp.
# RUN_LOG_DIR defaults to the temporary directory.
readonly HOME="${HOME:-}"
readonly PATH="${PATH:-}"
readonly TMPDIR="${TMPDIR:-/tmp}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."
readonly LIBRARY='crates/stats-core/src/lib.rs'
readonly PLUGIN_EDIT='
import json, sys
mode, wanted = sys.argv[1], "bash-standard@bashcheck"
plugins = json.load(sys.stdin)
if mode == "missing":
    plugins = [p for p in plugins if p["id"] != wanted]
for plugin in plugins:
    if plugin["id"] == wanted:
        plugin.update({"disabled": {"enabled": False}, "version": {"version": "0.0.1"}}.get(mode, {}))
print(json.dumps(plugins))
'

source "${SCRIPT_DIR}runtime.sh"
source "${SCRIPT_DIR}scratch.sh"
source "${SCRIPT_DIR}breaches.sh"
source "${SCRIPT_DIR}proof-breaches.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: test-checks.sh [-h | --help]
Run scripts/build.sh on scratch copies of the repository, each with one planted
breach, and confirm it stops for that reason. Nothing installed is changed.
Environment:
  RUN_LOG_DIR  directory for this run's log file (default: temporary directory)
Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Fail early if a required environment value is missing.
check_environment() {
  if [[ -z "${HOME}" ]]; then
    die 2 'HOME must be set'
  fi
  if [[ -z "${PATH}" ]]; then
    die 2 'PATH must be set'
  fi
  if [[ -z "${TMPDIR}" ]]; then
    die 2 'TMPDIR must not be empty'
  fi
}

# Plant each construct QUA-3 forbids, one at a time, in documented and formatted code.
plant_rust() {
  local work="${1:?directory required}"
  local head=$'\n/// Planted breach.\n#[must_use]\npub fn planted(value: Option<u8>) -> u8 {\n'
  local doc=$'\n/// Planted breach.\n///\n/// # Panics\n/// Always.\n'
  local takes="${doc}"$'#[must_use]\npub fn planted(value: Option<u8>) -> u8 {\n'

  log INFO 'planting Rust breaches'
  scratch::copy "${work}" "${PROJECT_DIR}"
  printf '%s    let other = unsafe { 0 };\n    value.unwrap_or(other)\n}\n' "${head}" \
    >> "${work}/copy/${LIBRARY}"
  scratch::expect "${work}" fail 'usage of an `unsafe` block'
  scratch::copy "${work}" "${PROJECT_DIR}"
  printf '%s    value.unwrap()\n}\n' "${takes}" >> "${work}/copy/${LIBRARY}"
  scratch::expect "${work}" fail 'used `unwrap()`'
  scratch::copy "${work}" "${PROJECT_DIR}"
  printf '%s    value.expect("planted")\n}\n' "${takes}" >> "${work}/copy/${LIBRARY}"
  scratch::expect "${work}" fail 'used `expect()`'
  scratch::copy "${work}" "${PROJECT_DIR}"
  printf '%spub fn planted() {\n    panic!("planted");\n}\n' "${doc}" >> "${work}/copy/${LIBRARY}"
  scratch::expect "${work}" fail '`panic` should not be present'
}

# Show that no setting in the code escapes QUA-3, and that tests stay exempt.
plant_escapes() {
  local work="${1:?directory required}"
  local body=$'pub fn planted(value: Option<u8>) -> u8 {\n    value.unwrap()\n}\n'
  local head=$'\n/// Planted breach.\n///\n/// # Panics\n/// Always.\n#[must_use]\n'
  local tests=$'\n#[cfg(test)]\nmod tests {\n'
  local helper=$'    fn exempt(value: Option<u8>, other: Result<u8, u8>) {\n'
  local panics=$'    #[test]\n    #[should_panic(expected = "planted")]\n    fn stops() {\n'
  local manifest="${work}/copy/crates/stats-core/Cargo.toml"
  local text

  log INFO 'planting ways round the lints'
  scratch::copy "${work}" "${PROJECT_DIR}"
  printf '%s#[allow(clippy::unwrap_used)]\n%s' "${head}" "${body}" >> "${work}/copy/${LIBRARY}"
  scratch::expect "${work}" fail 'incompatible with previous forbid'
  scratch::copy "${work}" "${PROJECT_DIR}"
  text="$(< "${manifest}")"
  printf '%s\n' "${text/$'[lints]\nworkspace = true'/}" > "${manifest}"
  printf '%s%s' "${head}" "${body}" >> "${work}/copy/${LIBRARY}"
  scratch::expect "${work}" fail 'used `unwrap()`'
  scratch::copy "${work}" "${PROJECT_DIR}"
  {
    # Every region runs, so that coverage stays at 100% (QUA-1).
    printf '%s%s' "${tests}" "${helper}"
    printf '        assert_eq!(value.unwrap(), other.expect("ok"));\n    }\n\n'
    printf '    #[test]\n    fn run() {\n        exempt(Some(1), Ok(1));\n    }\n\n'
    printf '%s        panic!("planted");\n    }\n}\n' "${panics}"
  } >> "${work}/copy/${LIBRARY}"
  scratch::expect "${work}" pass 'PASS  build'
}

# Plant a file of each language that breaks its standard.
plant_standards() {
  local work="${1:?directory required}"

  log INFO 'planting standards breaches'
  scratch::copy "${work}" "${PROJECT_DIR}"
  printf '#\tplanted\n### skipped a level\n' > "${work}/copy/planted.md"
  scratch::expect "${work}" fail 'planted.md'
  scratch::copy "${work}" "${PROJECT_DIR}"
  printf '#!/usr/bin/env bash\necho $1\n' > "${work}/copy/planted"
  scratch::expect "${work}" fail 'planted does not conform to the Bash standard'
  scratch::copy "${work}" "${PROJECT_DIR}"
  printf 'import os\nx=1\n' > "${work}/copy/planted.py"
  scratch::expect "${work}" fail 'planted.py'
}

# Change the recorded tool list, then remove an entry from it.
plant_versions() {
  local work="${1:?directory required}"
  local file="${work}/copy/config/tools.yaml"
  local text

  log INFO 'planting tool list breaches'
  scratch::copy "${work}" "${PROJECT_DIR}"
  text="$(< "${file}")"
  printf '%s\n' "${text/gitleaks: \"/gitleaks: \"9}" > "${file}"
  scratch::expect "${work}" fail 'gitleaks is '
  printf '%s\n' "${text/gitleaks: /#}" > "${file}"
  scratch::expect "${work}" fail 'tool list has no version for gitleaks'
}

# Alter a copy of one checker file and point the set-up check at it.
plant_checksum() {
  local work="${1:?directory required}"
  local language

  log INFO 'planting a wrong checksum'
  scratch::copy "${work}" "${PROJECT_DIR}"
  for language in python bash markdown; do
    mkdir -p "${work}/dsc/${language}/dist"
    cp -- "${HOME}/dsc/${language}/dist/${language}check.pyz" "${work}/dsc/${language}/dist/"
  done
  printf 'x' >> "${work}/dsc/bash/dist/bashcheck.pyz"
  scratch::expect "${work}" fail 'bashcheck.pyz is not the published one' "DSC_PARENT=${work}"
}

# Put a false claude first on PATH, so that a plugin looks missing, disabled or old.
plant_plugins() {
  local work="${1:?directory required}"
  local listing
  local real
  local mode

  log INFO 'planting plugin breaches'
  scratch::copy "${work}" "${PROJECT_DIR}"
  listing="$(claude plugin list --json)"
  real="$(command -v claude)"
  mkdir -p "${work}/fake"
  printf '#!/usr/bin/env bash\nif [[ "$1" == plugin ]]; then cat %q; else exec %q "$@"; fi\n' \
    "${work}/plugins.json" \
    "${real}" \
    > "${work}/fake/claude"
  chmod +x "${work}/fake/claude"
  for mode in missing disabled version; do
    python3.13 -I -c "${PLUGIN_EDIT}" "${mode}" <<< "${listing}" > "${work}/plugins.json"
    case "${mode}" in
      missing)
        scratch::expect "${work}" fail 'bashcheck is not installed' "PATH=${work}/fake:${PATH}"
        ;;
      disabled)
        scratch::expect "${work}" fail 'bashcheck is not enabled' "PATH=${work}/fake:${PATH}"
        ;;
      *)
        scratch::expect "${work}" fail 'bashcheck is 0.0.1' "PATH=${work}/fake:${PATH}"
        ;;
    esac
  done
}

# Hide one tool by building a PATH of small stand-ins for every other program.
plant_missing_tool() {
  local work="${1:?directory required}"
  local -a folders=()
  local folder
  local program
  local stand_in

  log INFO 'planting a missing tool'
  scratch::copy "${work}" "${PROJECT_DIR}"
  mkdir -p "${work}/path"
  IFS=':' read -r -a folders <<< "${PATH}"
  for folder in "${folders[@]}"; do
    for program in "${folder}"/*; do
      stand_in="${work}/path/${program##*/}"
      if [[ -x "${program}" && "${program##*/}" != gitleaks && ! -e "${stand_in}" ]]; then
        printf '#!/bin/sh\nexec "%s" "$@"\n' "${program}" > "${stand_in}"
        chmod +x "${stand_in}"
      fi
    done
  done
  scratch::expect "${work}" fail 'gitleaks is not installed' "PATH=${work}/path"
}

# A cargo and rustc first on PATH that always fail must not be the ones used.
plant_other_rust() {
  local work="${1:?directory required}"
  local program

  log INFO 'planting another Rust on PATH'
  scratch::copy "${work}" "${PROJECT_DIR}"
  mkdir -p "${work}/other"
  for program in cargo rustc; do
    printf '#!/usr/bin/env bash\nexit 97\n' > "${work}/other/${program}"
    chmod +x "${work}/other/${program}"
  done
  scratch::expect "${work}" pass 'PASS  build' "PATH=${work}/other:${PATH}"
}

# Run every scenario in one scratch folder.
run_scenarios() {
  local work

  log INFO 'running the scenarios'
  work="$(mktemp -d "${TMPDIR%/}/test-checks.XXXXXX")"
  CLEANUP_PATHS+=("${work}")
  scratch::copy "${work}" "${PROJECT_DIR}"
  scratch::expect "${work}" pass 'PASS  build'
  plant_other_rust "${work}"
  plant_rust "${work}"
  plant_escapes "${work}"
  plant_standards "${work}"
  plant_versions "${work}"
  plant_checksum "${work}"
  plant_plugins "${work}"
  plant_missing_tool "${work}"
  breaches::all "${work}" "${PROJECT_DIR}"
  printf 'PASS  every planted breach stopped the build\n'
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
  require_commands cat chmod claude cp mkdir mktemp python3.13

  run_scenarios
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
