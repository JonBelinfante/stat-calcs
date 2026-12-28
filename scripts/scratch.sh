# script-kind: library
# Purpose: Copy the repository to a scratch folder and hold its build to an expected result.
# Requires: mkdir rm tar

# Make a fresh copy of the repository, without build output.
scratch::copy() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"

  log INFO 'copying the repository'
  rm -rf -- "${work:?no directory}/copy"
  mkdir -p "${work}/copy"
  # The copy is elsewhere, so note where Aeneas is beside the real repository.
  (
    cd -- "${project}/../aeneas"
    printf '%s' "${PWD}"
  ) > "${work}/aeneas-path"
  tar -C "${project}" --exclude=./target -cf - . | tar -C "${work}/copy" -xf -
}

# Run the copied build and require the given result, with the text that explains it.
scratch::expect() {
  local work="${1:?directory required}"
  local wanted="${2:?pass or fail required}"
  local text="${3:?text required}"
  local -a settings=("${@:4}")
  local found='pass'
  local output
  local file
  local aeneas
  local -a build=()

  log INFO "expecting ${wanted}: ${text}"
  aeneas="$(< "${work}/aeneas-path")"
  build=(env "AENEAS_PATH=${aeneas}" "${settings[@]}" "${BASH}" "${work}/copy/scripts/build.sh")
  output="$("${build[@]}" 2>&1)" || found='fail'
  shopt -s nullglob
  for file in "${work}/copy/target/build-logs/"*.log; do
    if [[ -f "${file}" ]]; then
      output+=$'\n'"$(< "${file}")"
    fi
  done
  if [[ "${found}" != "${wanted}" || "${output}" != *"${text}"* ]]; then
    printf '%s\n' "${output}"
    die 1 "expected ${wanted} with '${text}', got ${found}"
  fi
  printf 'ok    %s: %s\n' "${wanted}" "${text}"
}
