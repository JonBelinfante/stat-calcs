# script-kind: library
# Purpose: Hold the proofs to the recorded Lean, Aeneas and Charon versions (BLD-5).
# Requires: elan python3.13
# Depends: toollist

# Print each package of a Lake manifest as: name, revision, address and subfolder.
readonly PROOF_PINS_LIST='
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    for package in json.load(handle)["packages"]:
        print(package["name"], package["rev"], package["url"], package["subDir"] or "-")
'

# Print the packages of one Lake manifest.
proof_pins::packages() {
  local manifest="${1:?manifest required}"

  python3.13 -I -c "${PROOF_PINS_LIST}" "${manifest}"
}

# Stop unless the Lean project pins what config/tools.yaml records.
proof_pins::check_project() {
  local config="${1:?file required}"
  local aeneas
  local lean
  local installed
  local listing
  local entry

  log INFO 'checking the pins of the Lean project'
  aeneas="$(toollist::value "${config}" aeneas-commit)"
  lean="$(toollist::value "${config}" lean)"
  [[ "$(< proofs/lean-toolchain)" == "${lean}" ]] ||
    die 1 "FAIL  proofs/lean-toolchain is not the recorded ${lean}"
  # Refused here, so that no run downloads a toolchain by itself.
  installed="$(elan toolchain list)"
  [[ $'\n'"${installed}" == *$'\n'"${lean}"* ]] || die 1 "FAIL  ${lean} is not installed"
  [[ "$(< proofs/lakefile.toml)" == *$'\n'"rev = \"${aeneas}\""$'\n'* ]] ||
    die 1 "FAIL  proofs/lakefile.toml does not pin Aeneas ${aeneas}"
  listing="$(proof_pins::packages proofs/lake-manifest.json)"
  # The commit names the content, whichever address it is fetched from.
  entry="aeneas ${aeneas} "
  [[ $'\n'"${listing}" == *$'\n'"${entry}"*' backends/lean'* ]] ||
    die 1 "FAIL  proofs/lake-manifest.json does not pin Aeneas ${aeneas}"
}

# Print the path of aeneas or charon in a built checkout or an unpacked release.
proof_pins::program() {
  local folder="${1:?Aeneas folder required}"
  local name="${2:?aeneas or charon required}"
  local path="${folder}/${name}"

  if [[ -x "${folder}/bin/aeneas" ]]; then
    path="${folder}/bin/aeneas"
    [[ "${name}" == 'aeneas' ]] || path="${folder}/charon/bin/charon"
  fi
  [[ -x "${path}" ]] || die 1 "FAIL  there is no ${name} in ${folder}"
  printf '%s\n' "${path}"
}

# Stop unless the two translators report the recorded commits.
proof_pins::require_programs() {
  local config="${1:?file required}"
  local aeneas="${2:?aeneas required}"
  local charon="${3:?charon required}"
  local commit
  local found
  local short
  local -a ask=("${aeneas}" -version)

  log INFO 'checking the translators'
  commit="$(toollist::value "${config}" aeneas-commit)"
  found="$("${ask[@]}")"
  # A checkout reports the short commit; a release puts it after its date.
  short="${found##*[- ]}"
  [[ "${#short}" -ge 7 && "${commit}" == "${short}"* ]] ||
    die 1 "FAIL  ${aeneas} is ${found}, not the recorded Aeneas ${commit}"
  commit="$(toollist::value "${config}" charon-commit)"
  ask=("${charon}" version)
  found="$("${ask[@]}")"
  [[ "${found}" == *"(${commit})"* ]] ||
    die 1 "FAIL  ${charon} is ${found}, not the recorded Charon ${commit}"
}
