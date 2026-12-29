# script-kind: library
# Purpose: Run the checks on one commit, checked out on its own, for the Git hooks.
# Requires: cp git mkdir

# Forget the repository that Git named for its hook, so that no command below can touch it.
hook::unset_git_environment() {
  local names
  local name

  names="$(git rev-parse --local-env-vars)"
  while IFS= read -r name; do
    unset "${name}"
  done <<< "${names}"
}

# PRC-1 to PRC-9 on the real history, with the checker as committed. Not a step of the
# build: there the newest commit may be a stand-in, such as the one pre-commit.sh makes.
# With pending true, that commit's message is not yet known.
hook::run_process_guardrails() {
  local tree="${1:?checkout required}"
  local pending="${2:?true or false required}"
  local -a cmd=(python3.13 -E -s -B "${tree}/scripts/check_process.py")

  log INFO 'checking the process'
  cmd+=(--mode hook --repo "${tree}")
  if [[ "${pending}" == 'true' ]]; then
    cmd+=(--pending)
  fi
  "${cmd[@]}" || die 1 'the lifecycle guardrails failed'
}

# Run scripts/build.sh, as committed, in a fresh clone of one commit made in an empty
# folder. With a second commit given, only mutants in code changed since it are tested.
hook::run_checks() {
  local repository="${1:?repository required}"
  local commit="${2:?commit required}"
  local since="${3?commit or nothing required}"
  local folder="${4:?empty folder required}"
  local tree="${folder}/stat-calcs"
  local -a build=()
  local pending='false'

  log INFO "checking commit ${commit}"
  git clone --quiet --no-checkout -- "${repository}" "${tree}"
  git -C "${tree}" checkout --quiet --detach "${commit}"
  # The set-up check looks for Aeneas beside the repository, not beside the clone, and
  # the proofs use the repository's store of third-party Lean packages.
  # The runner's settings must not turn this Mac's full set-up check into the hosted one.
  build=(env -u GITHUB_ACTIONS -u HOSTED_TOOLS "AENEAS_PATH=${repository}/../aeneas")
  build+=("PROOF_CACHE=${repository}/target/proof-cache")
  build+=("${BASH}" "${tree}/scripts/build.sh")
  if [[ -n "${since}" ]]; then
    build+=(--mutants-since "${since}")
    pending='true'
  fi
  if ! "${build[@]}"; then
    mkdir -p "${repository}/target/hook-logs"
    cp -R "${tree}/target/build-logs/." "${repository}/target/hook-logs" ||
      log WARN 'there are no build logs to keep'
    die 1 "the checks failed on ${commit}; logs are in target/hook-logs"
  fi
  hook::run_process_guardrails "${tree}" "${pending}"
  # AS-04a2 adds the validation and verification agents here (AGT-5).
  printf 'note  agents: the validation and verification agents do not exist yet (AS-04a2)\n'
}
