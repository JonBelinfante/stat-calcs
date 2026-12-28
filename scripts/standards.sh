# script-kind: library
# Purpose: Ask Claude Code which plugins are installed, for the set-up and standards checks.
# Requires: claude python3.13

readonly STANDARDS_QUERY='
import json, sys
for plugin in json.load(sys.stdin):
    keys = ("id", "version", "enabled", "installPath", "readFromFolder")
    print(*(plugin.get(key) or "-" for key in keys), sep="|")
'

# Print one line for each plugin: id|version|enabled|installPath|readFromFolder.
standards::plugins() {
  local listing

  listing="$(claude plugin list --json)"
  python3.13 -I -c "${STANDARDS_QUERY}" <<< "${listing}"
}

# Print the line of one plugin from a listing, or nothing when it is not installed.
standards::entry() {
  local listing="${1?listing required}"
  local wanted="${2:?plugin id required}"
  local line

  while IFS= read -r line; do
    if [[ "${line%%|*}" == "${wanted}" ]]; then
      printf '%s\n' "${line}"
    fi
  done <<< "${listing}"
}
