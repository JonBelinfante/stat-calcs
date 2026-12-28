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
  # The copy is elsewhere, so note where Aeneas is beside the real repository, and where
  # the repository keeps its third-party Lean packages.
  (
    cd -- "${project}/../aeneas"
    printf '%s' "${PWD}"
  ) > "${work}/aeneas-path"
  (
    cd -- "${project}"
    printf '%s' "${PWD}/target/proof-cache"
  ) > "${work}/cache-path"
  tar -C "${project}" --exclude=./target -cf - . | tar -C "${work}/copy" -xf -
}

# Print the logs of the steps the copied build ran.
scratch::logs() {
  local folder="${1:?log folder required}"
  local file

  shopt -s nullglob
  for file in "${folder}/"*.log; do
    if [[ -f "${file}" ]]; then
      printf '\n%s' "$(< "${file}")"
    fi
  done
}

# Run the copied build and require the given result, with the text that explains it.
# Words before -- are environment settings; words after it are build options.
scratch::expect() {
  local work="${1:?directory required}"
  local wanted="${2:?pass or fail required}"
  local text="${3:?text required}"
  local -a settings=()
  local -a options=()
  local word
  local after='false'
  local found='pass'
  local output
  local aeneas
  local cache
  local -a build=()

  for word in "${@:4}"; do
    if [[ "${word}" == '--' ]]; then
      after='true'
    elif [[ "${after}" == 'true' ]]; then
      options+=("${word}")
    else
      settings+=("${word}")
    fi
  done
  log INFO "expecting ${wanted}: ${text}"
  aeneas="$(< "${work}/aeneas-path")"
  cache="$(< "${work}/cache-path")"
  build=(env "AENEAS_PATH=${aeneas}" "PROOF_CACHE=${cache}")
  build+=("${settings[@]}" "${BASH}" "${work}/copy/scripts/build.sh")
  build+=("${options[@]}")
  output="$("${build[@]}" 2>&1)" || found='fail'
  output+="$(scratch::logs "${work}/copy/target/build-logs")"
  if [[ "${found}" != "${wanted}" || "${output}" != *"${text}"* ]]; then
    printf '%s\n' "${output}"
    die 1 "expected ${wanted} with '${text}', got ${found}"
  fi
  printf 'ok    %s: %s\n' "${wanted}" "${text}"
}
