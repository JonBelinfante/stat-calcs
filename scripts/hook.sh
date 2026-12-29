# script-kind: library
# Purpose: Run the checks on one commit, checked out on its own, for the Git hooks and judge.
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

# Make a commit, on no branch, holding what is staged, with the parents it will have.
# Call it before the repository Git named is forgotten, so that its index is the one read.
hook::make_candidate() {
  local tree
  local merge_file
  local parent
  local -a cmd=(git -c user.name=hook -c user.email=hook@example.invalid commit-tree)

  log INFO 'recording what is staged'
  tree="$(git write-tree)"
  cmd+=("${tree}" -m candidate -p HEAD)
  merge_file="$(git rev-parse --git-path MERGE_HEAD)"
  if [[ -f "${merge_file}" ]]; then
    while IFS= read -r parent; do
      cmd+=(-p "${parent}")
    done < "${merge_file}"
  fi
  "${cmd[@]}"
}

# Check one commit out in a fresh clone made in an empty folder, as folder/stat-calcs.
hook::checkout() {
  local repository="${1:?repository required}"
  local commit="${2:?commit required}"
  local tree="${3:?empty folder required}/stat-calcs"

  log INFO "checking out ${commit}"
  git clone --quiet --no-checkout -- "${repository}" "${tree}"
  git -C "${tree}" checkout --quiet --detach "${commit}"
}

# Run scripts/build.sh and the process guardrails, as committed, in that clone. With a
# second commit given, only mutants in code changed since it are tested.
hook::build_checks() {
  local repository="${1:?repository required}"
  local commit="${2:?commit required}"
  local since="${3?commit or nothing required}"
  local tree="${4:?folder of the clone required}/stat-calcs"
  local -a build=()
  local pending='false'

  log INFO "checking commit ${commit}"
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
}

# Check out one commit in an empty folder and run every script check on it.
hook::run_checks() {
  local repository="${1:?repository required}"
  local commit="${2:?commit required}"
  local since="${3?commit or nothing required}"
  local folder="${4:?empty folder required}"

  hook::checkout "${repository}" "${commit}" "${folder}"
  hook::build_checks "${repository}" "${commit}" "${since}" "${folder}"
}

# Drop a record that an earlier run staged and no commit holds. After a change to the
# content it names no commit, and PRC-5 would fail before the agents could run again.
# A record brought in by a merge is a parent's, and stays.
hook::drop_staged_records() {
  local added
  local path

  log INFO 'dropping records that were staged and not committed'
  added="$(git diff --cached --name-only --diff-filter=A -- ':/records/verdicts')"
  while IFS= read -r path; do
    if [[ -n "${path}" ]] && ! git cat-file -e "MERGE_HEAD:${path}" 2> /dev/null; then
      git rm --quiet --force -- ":/${path}"
    fi
  done <<< "${added}"
}
