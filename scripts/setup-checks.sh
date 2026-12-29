# script-kind: library
# Purpose: Add a failed set-up check to the report, including a check for a missing tool.
# Requires: tee

# Add one failed check to the report.
setup_checks::record_failure() {
  local report="${1:?report required}"
  local label="${2:?label required}"

  printf 'FAIL  %s\n' "${label}" | tee -a "${report}"
}

# Report every named command that is missing.
setup_checks::report_missing() {
  local report="${1:?report required}"
  local name

  log INFO 'looking for tools'
  for name in "${@:2}"; do
    command -v "${name}" > /dev/null ||
      setup_checks::record_failure "${report}" "tool ${name} is installed"
  done
}
