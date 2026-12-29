# script-kind: library
# Purpose: The cases of test-hooks.sh that run the judge in the scratch repository.
# Requires: mv rm
# Depends: hook_cases

# A commit needs the record the judge staged, and the message it judged (AGT-5).
hook_judge_cases::records() {
  local work="${1:?directory required}"
  local repo="${work}/repo"
  local hook_file="${repo}/.git/stat-hooks/commit-msg"

  log INFO 'committing without and with a record'
  printf 'good again\n' > "${repo}/data"
  hook_cases::git "${work}" add data
  hook_cases::expect "${work}" fail commit -m unjudged
  hook_cases::said "${work}" 'there is no records/verdicts/'
  hook_cases::judge "${work}" judged
  hook_cases::expect "${work}" fail commit -m 'another message'
  hook_cases::said "${work}" 'no verdict record for this content and message'
  mv -- "${hook_file}" "${work}/commit-msg"
  hook_cases::expect "${work}" fail commit -F "${work}/message"
  hook_cases::said "${work}" 'there is no commit-msg hook'
  mv -- "${work}/commit-msg" "${hook_file}"
  printf 'good but changed\n' > "${repo}/data"
  hook_cases::git "${work}" add data
  hook_cases::expect "${work}" fail commit -F "${work}/message"
  hook_cases::said "${work}" 'there is no records/verdicts/'
  printf 'good again\n' > "${repo}/data"
  hook_cases::git "${work}" add data
  hook_cases::expect "${work}" pass commit -F "${work}/message"
}

# A change after a pass is judged again, and the earlier record does not stay staged.
hook_judge_cases::rejudged() {
  local work="${1:?directory required}"
  local repo="${work}/repo"
  local first
  local second

  log INFO 'judging changed content'
  printf 'first try\n' > "${repo}/data"
  hook_cases::git "${work}" add data
  hook_cases::judge "${work}" first-try
  first="$(hook_cases::git "${work}" diff --cached --name-only -- records)"
  printf 'second try\n' > "${repo}/data"
  hook_cases::git "${work}" add data
  hook_cases::judge "${work}" second-try
  second="$(hook_cases::git "${work}" diff --cached --name-only -- records)"
  [[ "${second}" != "${first}" && "${second}" != *$'\n'* ]] ||
    die 1 'the record of the earlier content stayed staged'
  hook_cases::expect "${work}" pass commit -F "${work}/message"
}

# The agents are not run on content that fails the scripts (TOK-5).
hook_judge_cases::unchecked_not_judged() {
  local work="${1:?directory required}"
  local repo="${work}/repo"
  local -a cmd=(env "CASES_RECORD=${work}/record" "${BASH}" scripts/judge.sh)

  log INFO 'judging content that fails the build'
  [[ -f "${work}/agent.ran" ]] || die 1 'the stand-in agent does not record its runs'
  rm -- "${work}/agent.ran"
  printf 'BROKEN\n' > "${repo}/data"
  hook_cases::git "${work}" add data
  hook_cases::message "${work}" broken
  cmd+=(--message "${work}/message")
  if (
    cd -- "${repo}"
    "${cmd[@]}"
  ) > "${work}/output" 2>&1; then
    die 1 'the judge passed content that fails the build'
  fi
  hook_cases::said "${work}" 'the checks failed'
  [[ ! -e "${work}/agent.ran" ]] || die 1 'the agents ran on content that fails the build'
  hook_cases::git "${work}" reset --quiet HEAD data
  hook_cases::git "${work}" checkout --quiet -- data
}
