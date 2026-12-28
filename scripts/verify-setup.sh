#!/usr/bin/env bash
# script-kind: executable
# Purpose: Check that one account is set up correctly before the build starts.
# Usage: verify-setup.sh [-h | --help]
# Requires: cat claude find gh git grep id opam openssl rustup shasum ssh-add ssh-keygen tee
# Exit codes: 0 success, 1 failure, 2 usage or configuration error
set -Eeuo pipefail

if (( BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] < 500 )); then
  printf '%s requires Bash 5.0 or later\n' "${0##*/}" >&2
  exit 1
fi

shopt -s inherit_errexit
export LC_COLLATE=C

# Environment: ROLE, OWNER_ACCOUNT, REPOSITORY, SHARED_DIR and HOME are required.
# RUN_LOG_DIR defaults to the temporary directory.
readonly ROLE="${ROLE:-}"
readonly OWNER_ACCOUNT="${OWNER_ACCOUNT:-}"
readonly REPOSITORY="${REPOSITORY:-}"
readonly SHARED_DIR="${SHARED_DIR:-}"
readonly HOME="${HOME:-}"

readonly SCRIPT_NAME="${0##*/}"
readonly SCRIPT_DIR="${0%"${SCRIPT_NAME}"}"
readonly PROJECT_DIR="${SCRIPT_DIR}.."

source "${SCRIPT_DIR}runtime.sh"

# Print how to run this script.
usage() {
  cat <<'USAGE'
Usage: verify-setup.sh [-h | --help]

Check this account's set-up and write a report. Change nothing else.

Environment:
  ROLE           owner or builder, matching the account you are signed in to (required)
  OWNER_ACCOUNT  short name of the owner's macOS account (required)
  REPOSITORY     GitHub repository as account/name (required)
  SHARED_DIR     shared folder (required)
  RUN_LOG_DIR    directory for this run's log file (default: temporary directory)

Exit codes: 0 success, 1 failure, 2 usage or configuration error
USAGE
}

# Fail early if a required environment value is missing or wrong.
check_environment() {
  if [[ -z "${ROLE}" ]]; then
    die 2 'ROLE must be set'
  fi
  if [[ -z "${OWNER_ACCOUNT}" ]]; then
    die 2 'OWNER_ACCOUNT must be set'
  fi
  if [[ -z "${REPOSITORY}" ]]; then
    die 2 'REPOSITORY must be set'
  fi
  if [[ -z "${SHARED_DIR}" ]]; then
    die 2 'SHARED_DIR must be set'
  fi
  if [[ -z "${HOME}" ]]; then
    die 2 'HOME must be set'
  fi
  [[ -d "${SHARED_DIR}/outputs" ]] || die 2 'the shared folder is missing (step 4)'
  [[ "${ROLE}" == 'owner' || "${ROLE}" == 'builder' ]] || die 2 'ROLE must be owner or builder'
}

# Add one failed check to the report.
record_failure() {
  local report="${1:?report required}"
  local label="${2:?label required}"

  printf 'FAIL  %s\n' "${label}" | tee -a "${report}"
}

# Report every named command that is missing.
report_missing() {
  local report="${1:?report required}"
  local name

  log INFO 'looking for tools'
  for name in "${@:2}"; do
    command -v "${name}" > /dev/null || record_failure "${report}" "tool ${name} is installed"
  done
}

# Report a path that lacks the expected owner and permission bits.
report_ownership() {
  local report="${1:?report required}"
  local path="${2:?path required}"
  local user="${3:?owner required}"
  local mode="${4:?mode required}"
  local found

  log INFO 'checking ownership'
  found="$(find "${path}" -maxdepth 0 -user "${user}" -perm "${mode}")" || found=''
  [[ -n "${found}" ]] || record_failure "${report}" "${path} is ${user} ${mode}"
}

# Report a published checker file whose checksum differs.
report_checksum() {
  local report="${1:?report required}"
  local name="${2:?name required}"
  local expected="${3:?checksum required}"
  local actual

  log INFO 'checking a checksum'
  actual="$(shasum -a 256 "${HOME}/dsc/${name}/dist/${name}check.pyz")" || actual=''
  [[ "${actual%% *}" == "${expected}" ]] || record_failure "${report}" "${name} checker checksum"
}

# Check the plugins and checksums that both accounts need.
report_standards() {
  local report="${1:?report required}"
  local plugins
  local name

  log INFO 'checking the standards plugins'
  plugins="$(claude plugin list)" || plugins=''
  for name in python-standard bash-standard markdown-standard; do
    [[ "${plugins}" == *"${name}"* ]] || record_failure "${report}" "plugin ${name} is listed"
  done
  report_checksum "${report}" python \
    eaa5c3b7d330fea2fde543739ca5eae36a562c7bac44e252f0813700b1a36014
  report_checksum "${report}" bash \
    cf6ee3a822232b5f069886c5be475af1a9f4663cdd88c19620ad5c672d031012
  report_checksum "${report}" markdown \
    02eab53b7865d0172a7d5f1b5a674fcdf8f342b62e498ed10bdc2f84956c92ab
}

# Check the documents and the signed approval.
report_approval() {
  local report="${1:?report required}"
  local tags
  local latest
  local name

  log INFO 'checking the documents and the approval'
  for name in CONSTITUTION.md SPEC.md SETUP.md START.md config/allowed_signers; do
    [[ -s "${PROJECT_DIR}/${name}" ]] || record_failure "${report}" "${name} is present"
  done
  tags="$(git -C "${PROJECT_DIR}" tag --list 'spec-approved*' --sort=-creatordate)"
  latest="${tags%%$'\n'*}"
  if [[ -z "${latest}" ]]; then
    record_failure "${report}" 'there is a spec-approved tag'
    return 0
  fi
  git -C "${PROJECT_DIR}" \
    -c gpg.format=ssh \
    -c gpg.ssh.allowedSignersFile=config/allowed_signers \
    tag \
    -v "${latest}" > /dev/null 2>&1 || record_failure "${report}" 'approval signature verifies'
  git -C "${PROJECT_DIR}" diff --quiet "${latest}" -- \
    CONSTITUTION.md \
    SPEC.md \
    config/allowed_signers || record_failure "${report}" 'documents match the approval'
}

# Check the owner's account, folders and signing key.
report_owner_local() {
  local report="${1:?report required}"
  local key="${HOME}/.ssh/array-stats-owner"
  local groups
  local public
  local held

  log INFO 'checking the owner account'
  [[ "$(id -un)" == "${OWNER_ACCOUNT}" ]] || record_failure "${report}" 'signed in as the owner'
  if groups="$(id -Gn builder)"; then
    [[ " ${groups} " != *' admin '* ]] ||
      record_failure "${report}" 'builder is not an administrator'
  else
    record_failure "${report}" 'builder account exists'
  fi
  report_ownership "${report}" "${PROJECT_DIR}/." "${OWNER_ACCOUNT}" 700
  report_ownership "${report}" "${SHARED_DIR}/inputs" "${OWNER_ACCOUNT}" 755
  report_ownership "${report}" "${SHARED_DIR}/verdicts" "${OWNER_ACCOUNT}" 755
  report_ownership "${report}" "${SHARED_DIR}/outputs" builder 755
  report_ownership "${report}" "${SHARED_DIR}/tls" builder 700
  if ssh-keygen -y -P '' -f "${key}" > /dev/null 2>&1; then
    record_failure "${report}" 'signing key needs a passphrase'
  fi
  if [[ ! -s "${key}.pub" ]]; then
    record_failure "${report}" 'signing key exists'
    return 0
  fi
  public="$(< "${key}.pub")"
  public="${public#* }"
  if held="$(ssh-add -L 2>&1)"; then
    [[ "${held}" != *"${public%% *}"* ]] || record_failure "${report}" 'key is not in ssh-agent'
  fi
}

# Check what has reached GitHub and where the model is.
report_owner_github() {
  local report="${1:?report required}"
  local found
  local name

  log INFO 'checking GitHub and the model'
  found="$(gh api "repos/${REPOSITORY}" --jq .private)" || found=''
  [[ "${found}" == 'false' ]] || record_failure "${report}" 'repository is public'
  found="$(git -C "${PROJECT_DIR}" ls-remote origin)" || found=''
  [[ "${found}" == *"$(git -C "${PROJECT_DIR}" rev-parse main)"* ]] ||
    record_failure "${report}" 'GitHub main matches local main'
  [[ "${found}" == *'refs/tags/spec-approved'* ]] ||
    record_failure "${report}" 'approval tag is on GitHub'
  [[ "${found}" != *'refs/heads/model'* ]] ||
    record_failure "${report}" 'model branch is not on GitHub'
  for name in model testdata/expected; do
    if git -C "${PROJECT_DIR}" cat-file -e "main:${name}" 2> /dev/null; then
      record_failure "${report}" "main does not hold ${name}"
    fi
    git -C "${PROJECT_DIR}" cat-file -e "model:${name}" 2> /dev/null ||
      record_failure "${report}" "model branch holds ${name}"
  done
}

# Check that the builder's own checks passed on the same commit.
report_builder_result() {
  local report="${1:?report required}"
  local builder="${SHARED_DIR}/outputs/setup-builder.txt"

  log INFO 'reading the builder report'
  grep -qx 'RESULT PASS' "${builder}" || record_failure "${report}" 'builder checks passed'
  grep -qx "COMMIT $(git -C "${PROJECT_DIR}" rev-parse main)" "${builder}" ||
    record_failure "${report}" 'builder checked the same commit'
}

# Check what the builder can and cannot reach.
report_builder_limits() {
  local report="${1:?report required}"
  local owner="${HOME%/*}/${OWNER_ACCOUNT}"
  local name

  log INFO 'checking the builder limits'
  [[ "$(id -un)" == 'builder' ]] || record_failure "${report}" 'signed in as builder'
  [[ " $(id -Gn) " != *' admin '* ]] || record_failure "${report}" 'not an administrator'
  [[ -d "${owner}" ]] || record_failure "${report}" 'owner account exists'
  if find "${owner}/sourceCode/stat-calcs" -maxdepth 1 > /dev/null 2>&1; then
    record_failure "${report}" 'cannot list the owner project'
  fi
  [[ ! -r "${owner}/.ssh/array-stats-owner" ]] ||
    record_failure "${report}" 'cannot read the owner signing key'
  for name in inputs verdicts; do
    [[ ! -w "${SHARED_DIR}/${name}" ]] || record_failure "${report}" "cannot write ${name}"
  done
  [[ -w "${SHARED_DIR}/outputs" ]] || record_failure "${report}" 'can write outputs'
}

# Check the certificates the builder serves with.
report_certificates() {
  local report="${1:?report required}"
  local tls="${SHARED_DIR}/tls"

  log INFO 'checking the certificates'
  openssl verify -CAfile "${tls}/rootCA.pem" "${tls}/server.pem" "${tls}/next.pem" > /dev/null ||
    record_failure "${report}" 'certificate chain is valid'
  openssl x509 -checkend 2592000 -noout -in "${tls}/server.pem" > /dev/null ||
    record_failure "${report}" 'certificate lasts 30 days'
  [[ ! -e "${tls}/rootCA-key.pem" ]] ||
    record_failure "${report}" 'no certificate authority key is shared'
}

# Check the build and proof tools.
report_builder_tools() {
  local report="${1:?report required}"
  local found
  local name

  log INFO 'checking the build tools'
  for name in cargo cargo-llvm-cov cargo-mutants cargo-fuzz cargo-audit cargo-deny samply lizard; do
    report_missing "${report}" "${name}"
  done
  found="$(rustup toolchain list)" || found=''
  for name in stable nightly; do
    [[ "${found}" == *"${name}"* ]] || record_failure "${report}" "Rust ${name} toolchain"
  done
  found="$(opam switch list)" || found=''
  [[ "${found}" == *'5.3.0'* ]] || record_failure "${report}" 'OCaml 5.3.0 switch'
  [[ -x "${HOME}/aeneas/bin/aeneas" ]] || record_failure "${report}" 'Aeneas is built'
  [[ -x "${HOME}/aeneas/charon/bin/charon" ]] || record_failure "${report}" 'Charon is built'
}

# Check the builder's clone and GitHub access.
report_builder_github() {
  local report="${1:?report required}"
  local answer

  log INFO 'checking the builder GitHub access'
  [[ ! -e "${PROJECT_DIR}/model" ]] || record_failure "${report}" 'clone holds no model'
  if git -C "${PROJECT_DIR}" rev-parse --verify origin/model > /dev/null 2>&1; then
    record_failure "${report}" 'clone holds no model branch'
  fi
  git -C "${PROJECT_DIR}" push --dry-run origin HEAD:refs/heads/setup-probe > /dev/null 2>&1 ||
    record_failure "${report}" 'token can push'
  if answer="$(gh api "repos/${REPOSITORY}/branches/main/protection" 2>&1)"; then
    record_failure "${report}" 'token cannot administer the repository'
  else
    [[ "${answer}" == *'not accessible'* ]] ||
      record_failure "${report}" 'token cannot administer the repository'
  fi
}

# Run every check for this account's role.
run_checks() {
  local report="${1:?report required}"

  local name

  log INFO 'running the checks'
  for name in git gh python3.13 pipx claude elan opam mkcert gitleaks prometheus grafana maxima; do
    report_missing "${report}" "${name}"
  done
  report_missing "${report}" testssl.sh
  report_standards "${report}"
  report_approval "${report}"
  if [[ "${ROLE}" == 'owner' ]]; then
    report_owner_local "${report}"
    report_owner_github "${report}"
    report_builder_result "${report}"
  else
    report_builder_limits "${report}"
    report_certificates "${report}"
    report_builder_tools "${report}"
    report_builder_github "${report}"
  fi
}

# Write the report and fail if any check failed.
write_report() {
  local report="${HOME}/setup-owner.txt"
  local head

  log INFO 'writing the report'
  if [[ "${ROLE}" == 'builder' ]]; then
    report="${SHARED_DIR}/outputs/setup-builder.txt"
  fi
  head="$(git -C "${PROJECT_DIR}" rev-parse main)"
  printf 'SET-UP CHECK %s\nCOMMIT %s\n' "${ROLE}" "${head}" | tee "${report}"
  run_checks "${report}"
  if grep -q '^FAIL ' "${report}"; then
    printf 'RESULT FAIL\n' | tee -a "${report}"
    return 1
  fi
  printf 'RESULT PASS\n' | tee -a "${report}"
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
  require_commands cat claude find gh git grep id opam openssl rustup shasum ssh-add ssh-keygen tee
  check_environment

  write_report
}

trap 'on_error "${LINENO}" "${BASH_COMMAND}"' ERR
trap cleanup EXIT

trap_signals

main "$@"
