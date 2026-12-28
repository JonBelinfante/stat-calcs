# script-kind: library
# Purpose: Read the recorded tool versions and report differences from them.
# Requires: none

# One line of the tool list: a name and its quoted version.
readonly TOOLLIST_ENTRY='^([a-z][a-z0-9-]*): "([^"]+)"$'

# Report one failed check.
toollist::failure() {
  local message="${1:?message required}"

  printf 'FAIL  %s\n' "${message}"
}

# Print the version recorded for a name, or nothing.
toollist::value() {
  local config="${1:?file required}"
  local name="${2:?name required}"
  local line

  while IFS= read -r line || [[ -n "${line}" ]]; do
    if [[ "${line}" =~ ${TOOLLIST_ENTRY} && "${BASH_REMATCH[1]}" == "${name}" ]]; then
      printf '%s\n' "${BASH_REMATCH[2]}"
    fi
  done < "${config}"
}

# Report lines that are not understood, repeated or unknown names, and missing names.
toollist::names() {
  local config="${1:?file required}"
  local -a names=("${@:2}")
  local line
  local name
  local -A required=()
  local -A seen=()

  log INFO 'checking the tool list'
  for name in "${names[@]}"; do
    required[${name}]=1
  done
  while IFS= read -r line || [[ -n "${line}" ]]; do
    if [[ -z "${line}" || "${line}" == '#'* ]]; then
      continue
    fi
    if [[ ! "${line}" =~ ${TOOLLIST_ENTRY} ]]; then
      toollist::failure "tool list line is not understood: ${line}"
      continue
    fi
    name="${BASH_REMATCH[1]}"
    [[ -z "${seen[${name}]:-}" ]] || toollist::failure "tool list repeats ${name}"
    [[ -n "${required[${name}]:-}" ]] || toollist::failure "tool list has unknown ${name}"
    seen[${name}]=1
  done < "${config}"
  for name in "${names[@]}"; do
    [[ -n "${seen[${name}]:-}" ]] || toollist::failure "tool list has no version for ${name}"
  done
}

# Report a value that differs from the recorded one.
toollist::match() {
  local config="${1:?file required}"
  local name="${2:?name required}"
  local found="${3:-nothing}"
  local recorded

  recorded="$(toollist::value "${config}" "${name}")"
  [[ "${found}" == "${recorded}" ]] ||
    toollist::failure "${name} is ${found}, but ${recorded:-nothing} is recorded"
}
