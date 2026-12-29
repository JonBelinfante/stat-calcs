# script-kind: library
# Purpose: The commits and pushes that test-hooks.sh makes in a scratch repository.
# Requires: chmod cp git mkdir
# Depends: hook_judge_cases

# Stands in for build.sh: it fails on BROKEN, on a missing listed file, and when Git's or a
# GitHub runner's variables reach it. It records its arguments beside the scratch repository.
readonly CASES_BUILD='#!/usr/bin/env bash
set -eu
cd "${0%/*}/.."
mkdir -p target/build-logs
printf "%s\n" "build $*" >> "${CASES_RECORD}"
[[ -z "${GIT_DIR:-}${GIT_INDEX_FILE:-}${GIT_WORK_TREE:-}" ]]
[[ -z "${GITHUB_ACTIONS:-}${HOSTED_TOOLS:-}" ]]
[[ "$(< data)" != *BROKEN* ]]
while IFS= read -r name; do [[ -f "${name}" ]]; done < list
'
# Stands in for check_process.py: it records its options and fails on UNRECORDED.
readonly CASES_PROCESS='import os, pathlib, sys
options = [word for word in sys.argv[1:] if word.startswith("--") and word != "--repo"]
with open(os.environ["CASES_RECORD"], "a") as record:
    print("process", *options, file=record)
data = pathlib.Path(sys.argv[0]).parent.parent / "data"
sys.exit("UNRECORDED" in data.read_text())
'
# Stands in for the agent program: a clean pass, with no model called.
readonly CASES_AGENT='#!/usr/bin/env bash
[[ "${1}" != --version ]] || { printf "stand-in\n"; exit 0; }
cat > /dev/null
printf "run\n" >> "${0}.ran"
answer="{\"verdict\":\"pass\",\"findings\":[],\"observations\":[],\"earlier\":[]}"
printf "%s\n" "{\"type\":\"result\",\"is_error\":false,\"structured_output\":${answer}}"
'
readonly CASES_PROGRAM='CLAUDE = str(HOME / ".local" / "bin" / "claude")'

# Run git in the scratch repository, with a planted identity and no signing.
hook_cases::git() {
  local work="${1:?directory required}"
  local -a cmd=(env "CASES_RECORD=${work}/record" GITHUB_ACTIONS=true HOSTED_TOOLS=planted)

  cmd+=(git -C "${work}/repo")
  cmd+=(-c user.name=planted -c user.email=planted@example.invalid)
  cmd+=(-c commit.gpgsign=false -c tag.gpgsign=false "${@:2}")
  "${cmd[@]}"
}

# Require a git command to succeed or to be stopped.
hook_cases::expect() {
  local work="${1:?directory required}"
  local wanted="${2:?pass or fail required}"
  local -a words=("${@:3}")
  local found='pass'

  hook_cases::git "${work}" "${words[@]}" > "${work}/output" 2>&1 || found='fail'
  if [[ "${found}" != "${wanted}" ]]; then
    printf '%s\n' "$(< "${work}/output")" "${words[@]}"
    die 1 "expected ${wanted}, got ${found}"
  fi
  printf 'ok    %s: git' "${wanted}"
  printf ' %s' "${words[@]}"
  printf '\n'
}

# Require the last command's output to give a reason.
hook_cases::said() {
  local work="${1:?directory required}"
  local text="${2:?text required}"

  if [[ "$(< "${work}/output")" != *"${text}"* ]]; then
    printf '%s\n' "$(< "${work}/output")"
    die 1 "expected the reason '${text}'"
  fi
  printf 'ok    reason: %s\n' "${text}"
}

# Write a well-formed commit message.
hook_cases::message() {
  local work="${1:?directory required}"
  local name="${2:?subject required}"

  printf 'AS-01: %s\n\nWhy: to test.\nRequirements: QUA-1\nVerification: none.\n' \
    "${name}" > "${work}/message"
}

# Run scripts/judge.sh on what is staged, with the stand-in agent.
hook_cases::judge() {
  local work="${1:?directory required}"
  local name="${2:?subject required}"
  local -a cmd=(env "CASES_RECORD=${work}/record" "${BASH}" scripts/judge.sh)

  hook_cases::message "${work}" "${name}"
  cmd+=(--message "${work}/message")
  if ! (
    cd -- "${work}/repo"
    "${cmd[@]}"
  ) > "${work}/output" 2>&1; then
    printf '%s\n' "$(< "${work}/output")"
    die 1 "the judge did not pass ${name}"
  fi
}

# Judge what is staged, then commit it with the message that was judged.
hook_cases::commit() {
  local work="${1:?directory required}"
  local name="${2:?subject required}"

  hook_cases::judge "${work}" "${name}"
  hook_cases::expect "${work}" pass commit -F "${work}/message"
}

# Put the real scripts in the scratch repository, with a stand-in for the agent program
# and the few documents the judge reads.
hook_cases::judge_setup() {
  local work="${1:?directory required}"
  local scripts="${2:?scripts folder required}"
  local text

  log INFO 'setting up the judge'
  cp -- "${scripts}"*.py "${work}/repo/scripts/"
  cp -R -- "${scripts}agents" "${work}/repo/scripts/agents"
  printf '%s' "${CASES_AGENT}" > "${work}/agent"
  chmod +x "${work}/agent"
  text="$(< "${scripts}judge_agent.py")"
  [[ "${text}" == *"${CASES_PROGRAM}"* ]] || die 1 'the agent program cannot be replaced'
  printf '%s\n' "${text/"${CASES_PROGRAM}"/CLAUDE = \"${work}/agent\"}" \
    > "${work}/repo/scripts/judge_agent.py"
  mkdir -p "${work}/repo/config" "${work}/repo/docs"
  printf '**AS-01 Planted**\n\n- Depends on: nothing\n\n- **QUA-1** A planted rule.\n' \
    > "${work}/repo/SPEC.md"
  printf '| ART-1 | A planted article. |\n' > "${work}/repo/CONSTITUTION.md"
  printf '# Deviations\n' > "${work}/repo/DEVIATIONS.md"
  printf '# Checklist\n' > "${work}/repo/docs/REVIEW-CHECKLIST.md"
  printf '{"added": {}, "split": {}}\n' > "${work}/repo/config/tickets.json"
}

# Make the repository, its hooks, its remote and a first commit on a branch.
hook_cases::setup() {
  local work="${1:?directory required}"
  local scripts="${2:?scripts folder required}"
  local name
  local -a cmd=()

  log INFO 'making the scratch repository'
  mkdir -p "${work}/repo/scripts"
  git init --quiet --bare "${work}/remote.git"
  git -C "${work}/repo" init --quiet --initial-branch=build
  cp -- "${scripts}judge.sh" "${scripts}commit-msg.sh" "${work}/repo/scripts/"
  for name in pre-commit.sh pre-push.sh hook.sh runtime.sh install-hooks.sh; do
    cp -- "${scripts}${name}" "${work}/repo/scripts/${name}"
  done
  hook_cases::judge_setup "${work}" "${scripts}"
  printf '%s' "${CASES_BUILD}" > "${work}/repo/scripts/build.sh"
  printf '%s' "${CASES_PROCESS}" > "${work}/repo/scripts/check_process.py"
  printf 'good\n' > "${work}/repo/data"
  : > "${work}/repo/list"
  printf 'target/\n' > "${work}/repo/.gitignore"
  hook_cases::git "${work}" add --all
  hook_cases::git "${work}" commit --quiet --message first
  hook_cases::git "${work}" remote add origin "${work}/remote.git"
  # The first commit is already on the remote, so a push does not ask for its verdict.
  hook_cases::git "${work}" push --quiet --no-verify origin build
  cmd=("${BASH}" "${work}/repo/scripts/install-hooks.sh")
  "${cmd[@]}" > "${work}/output" 2>&1 ||
    die 1 'the hooks could not be installed'
}

# A commit is judged by what it will hold, not by the files on disk.
hook_cases::commits() {
  local work="${1:?directory required}"
  local repo="${work}/repo"

  log INFO 'making commits'
  printf 'BROKEN\n' > "${repo}/data"
  hook_cases::git "${work}" add data
  hook_cases::expect "${work}" fail commit -m staged-broken
  printf 'repaired only on disk\n' > "${repo}/data"
  hook_cases::expect "${work}" fail commit -m partly-staged
  hook_cases::git "${work}" add data
  printf 'BROKEN on disk only\n' > "${repo}/data"
  hook_cases::commit "${work}" good-staged
  hook_cases::expect "${work}" fail commit -a -m all-broken
  hook_cases::expect "${work}" fail commit -m path-broken data
  hook_cases::git "${work}" checkout --quiet -- data
  printf 'extra\n' > "${repo}/list"
  : > "${repo}/extra"
  hook_cases::git "${work}" add list
  hook_cases::expect "${work}" fail commit -m needs-untracked-file
  hook_cases::git "${work}" add extra
  hook_cases::commit "${work}" with-the-file
  [[ "$(< "${work}/record")" == *'build --mutants-since HEAD~1'* ]] ||
    die 1 'pre-commit did not test the changed code'
  [[ "$(< "${work}/record")" == *'process --mode --pending'* ]] ||
    die 1 'pre-commit did not check the process of a pending commit'
  printf 'UNRECORDED\n' > "${repo}/data"
  hook_cases::git "${work}" add data
  hook_cases::expect "${work}" fail commit -m process-breach
  hook_cases::git "${work}" reset --quiet HEAD data
  hook_cases::git "${work}" checkout --quiet -- data
}

# Every commit being pushed needs a saved pass, not only the newest.
hook_cases::unjudged_pushes() {
  local work="${1:?directory required}"

  log INFO 'pushing without verdicts'
  printf 'unjudged\n' > "${work}/repo/data"
  hook_cases::git "${work}" commit --quiet --no-verify -a -m unjudged
  hook_cases::expect "${work}" fail push origin build
  hook_cases::said "${work}" 'has no saved verdict'
  printf 'judged on top\n' > "${work}/repo/data"
  hook_cases::git "${work}" add data
  hook_cases::commit "${work}" on-top
  hook_cases::expect "${work}" fail push origin build
  hook_cases::said "${work}" 'has no saved verdict'
  hook_cases::git "${work}" reset --quiet --hard origin/build
  printf 'judged, then reworded\n' > "${work}/repo/data"
  hook_cases::git "${work}" add data
  hook_cases::judge "${work}" reworded
  hook_cases::git "${work}" commit --quiet --no-verify -m 'other words'
  hook_cases::expect "${work}" fail push origin build
  hook_cases::said "${work}" "its message is not the commit's message"
  hook_cases::git "${work}" reset --quiet --hard origin/build
  printf 'judged and pushed\n' > "${work}/repo/data"
  hook_cases::git "${work}" add data
  hook_cases::commit "${work}" pushed
  hook_cases::expect "${work}" pass push origin build
}

# Only a passing fast-forward of a branch other than main may be pushed.
hook_cases::pushes() {
  local work="${1:?directory required}"
  local first

  log INFO 'making pushes'
  : > "${work}/record"
  hook_cases::expect "${work}" pass push origin build
  [[ "$(< "${work}/record")" == $'build \nprocess --mode' ]] ||
    die 1 'pre-push did not run the full build, then the whole process check'
  hook_cases::expect "${work}" fail push origin build:main
  hook_cases::git "${work}" tag planted-tag
  hook_cases::expect "${work}" fail push origin planted-tag
  hook_cases::expect "${work}" fail push origin :build
  first="$(hook_cases::git "${work}" rev-parse HEAD~1)"
  hook_cases::expect "${work}" fail push --force origin "${first}:refs/heads/build"
  hook_cases::unjudged_pushes "${work}"
  printf 'BROKEN\n' > "${work}/repo/data"
  hook_cases::git "${work}" commit --quiet --no-verify -a -m unchecked
  hook_cases::expect "${work}" fail push origin build
  printf 'UNRECORDED\n' > "${work}/repo/data"
  hook_cases::git "${work}" commit --quiet --no-verify -a -m unrecorded
  hook_cases::expect "${work}" fail push origin build
}

# Nothing is committed on main.
hook_cases::main_branch() {
  local work="${1:?directory required}"

  log INFO 'committing on main'
  hook_cases::git "${work}" checkout --quiet -b main HEAD~1
  printf 'good on main\n' > "${work}/repo/data"
  hook_cases::git "${work}" add data
  hook_cases::expect "${work}" fail commit -m on-main
}

# Run every case in one scratch folder.
hook_cases::all() {
  local work="${1:?directory required}"
  local scripts="${2:?scripts folder required}"

  hook_cases::setup "${work}" "${scripts}"
  hook_cases::commits "${work}"
  hook_judge_cases::records "${work}"
  hook_judge_cases::rejudged "${work}"
  hook_judge_cases::unchecked_not_judged "${work}"
  hook_cases::pushes "${work}"
  hook_cases::main_branch "${work}"
}
