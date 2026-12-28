# script-kind: library
# Purpose: Build the proofs from fresh, over cached third-party packages, and audit them.
# Requires: cat cmp cp find git grep mkdir python3.13 rm shasum
# Depends: proof_pins

# Copy a Lake manifest, naming another folder for the packages.
readonly PROOF_BUILD_MANIFEST='
import json, sys
with open(sys.argv[1], encoding="utf-8") as handle:
    manifest = json.load(handle)
manifest["packagesDir"] = sys.argv[3]
with open(sys.argv[2], "w", encoding="utf-8") as handle:
    json.dump(manifest, handle, indent=1)
'

# Name the cache after everything that decides which packages are fetched.
proof_build::key() {
  local text
  local sum

  text="$(cat proofs/lean-toolchain proofs/lakefile.toml proofs/lake-manifest.json)"
  sum="$(shasum -a 256 <<< "${text}")"
  printf '%s\n' "${sum:0:16}"
}

# Make a new project folder holding our files. Only third-party packages come from the
# store, so a proof of ours is never taken from an earlier run.
proof_build::prepare() {
  local work="${1:?project folder required}"
  local store="${2:?absolute store required}"

  log INFO "preparing ${work}"
  rm -rf -- "${work:?}"
  mkdir -p "${work}"
  cp -R proofs/lean-toolchain proofs/StatsCore "${work}/"
  # Lake takes the package folder from both files, so both name the store.
  {
    printf 'packagesDir = "%s"\n' "${store}/packages"
    cat proofs/lakefile.toml
  } > "${work}/lakefile.toml"
  python3.13 -I -c "${PROOF_BUILD_MANIFEST}" \
    proofs/lake-manifest.json \
    "${work}/lake-manifest.json" \
    "${store}/packages"
  cp -- "${work}/lake-manifest.json" "${work}/manifest.pinned"
  # A store that was never finished is fetched again from nothing.
  [[ -f "${store}/ready" ]] || rm -rf -- "${store:?}"
  mkdir -p "${store}/packages"
}

# Run lake in the project folder, with the pinned Lean and no settings from outside.
proof_build::lake() {
  local work="${1:?project folder required}"
  local store="${2:?store required}"
  local lean
  local -a cmd=(env -u LEAN_PATH -u LEAN_SRC_PATH -u LAKE_PKG_URL_MAP)

  log INFO "running lake in ${work}"
  lean="$(< "${work}/lean-toolchain")"
  # Named outright: from another folder elan would fetch and use its default toolchain.
  cmd+=("ELAN_TOOLCHAIN=${lean}")
  # CI stops Aeneas compiling its tactics to native code, here as on a hosted runner.
  cmd+=(CI=true MATHLIB_NO_CACHE_ON_UPDATE=1 "MATHLIB_CACHE_DIR=${store}/mathlib")
  cmd+=(LAKE_ARTIFACT_CACHE=false lake "${@:3}")
  (
    cd -- "${work}"
    "${cmd[@]}"
  )
}

# Fetch the packages, and Mathlib's compiled files for the modules that are imported.
proof_build::fetch() {
  local work="${1:?project folder required}"
  local store="${2:?store required}"
  local found
  local line
  local -A modules=()

  proof_build::lake "${work}" "${store}" env true
  found="$(grep -rohE --include='*.lean' \
    '^(public )?(meta )?import (all )?Mathlib\.[A-Za-z0-9_.]+' \
    "${work}/StatsCore" \
    "${store}/packages/aeneas/backends/lean")"
  while IFS= read -r line; do
    modules[${line##* }]=1
  done <<< "${found}"
  proof_build::lake "${work}" "${store}" exe cache get "${!modules[@]}"
}

# Stop unless every package is at its pinned commit and unchanged, and the packages under
# Aeneas are the ones Aeneas itself pins.
proof_build::verify_packages() {
  local store="${1:?store required}"
  local listing
  local theirs
  local name
  local commit
  local line
  local -a fields=()
  local folder
  local head
  local changes

  log INFO 'checking the packages'
  listing="$(proof_pins::packages proofs/lake-manifest.json)"
  theirs="$(proof_pins::packages "${store}/packages/aeneas/backends/lean/lake-manifest.json")"
  while IFS= read -r line; do
    read -r -a fields <<< "${line}"
    name="${fields[0]}"
    commit="${fields[1]}"
    folder="${store}/packages/${name}"
    head="$(git -C "${folder}" rev-parse HEAD)"
    changes="$(git -C "${folder}" status --porcelain)"
    [[ "${head}" == "${commit}" && -z "${changes}" ]] ||
      die 1 "FAIL  ${folder} is not ${commit} unchanged; delete ${store}"
    [[ "${name}" == 'aeneas' || $'\n'"${theirs}" == *$'\n'"${name} ${commit} "* ]] ||
      die 1 "FAIL  Aeneas does not pin ${name} at ${commit}"
  done <<< "${listing}"
  # Every package is whole, so keep the store even if a proof then fails.
  : > "${store}/ready"
}

# Build every proof. An unfinished one is refused, even where a file silences the error.
proof_build::build() {
  local work="${1:?project folder required}"
  local store="${2:?store required}"
  local output
  local status=0

  output="$(proof_build::lake "${work}" "${store}" build --no-cache 2>&1)" || status=1
  printf '%s\n' "${output}"
  (( status == 0 )) || die 1 'FAIL  the proofs do not build'
  [[ "${output}" != *'declaration uses `sorry`'* ]] || die 1 'FAIL  a proof is unfinished'
  cmp -- "${work}/manifest.pinned" "${work}/lake-manifest.json" ||
    die 1 'FAIL  lake changed the manifest'
}

# Import every module of ours into the audit and run it.
proof_build::audit() {
  local work="${1:?project folder required}"
  local store="${2:?store required}"
  local files
  local file
  local output
  local status=0

  log INFO 'auditing the proofs'
  files="$(cd -- "${work}" && find StatsCore -name '*.lean')"
  {
    while IFS= read -r file; do
      file="${file%.lean}"
      printf 'import %s\n' "${file//\//.}"
    done <<< "${files}"
    cat proofs/Audit.lean
  } > "${work}/AuditRun.lean"
  output="$(proof_build::lake "${work}" "${store}" env lean AuditRun.lean 2>&1)" || status=1
  printf '%s\n' "${output}"
  [[ "${status}" == 0 && "${output}" == *'AUDITED '* ]] || die 1 'FAIL  the audit of the proofs'
  printf 'note  proofs: audited %s\n' "${output##*AUDITED }"
}
