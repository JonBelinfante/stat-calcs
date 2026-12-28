# script-kind: library
# Purpose: Translate the core to Lean afresh and compare it with the committed translation.
# Requires: cp diff find head mkdir rm

# What could swap the compiler Charon runs, or change what it compiles.
readonly -a PROOF_TRANSLATE_UNSET=(
  RUSTC RUSTDOC RUSTFLAGS CARGO_ENCODED_RUSTFLAGS RUSTC_WRAPPER RUSTC_WORKSPACE_WRAPPER
  CARGO_BUILD_RUSTC CARGO_BUILD_RUSTFLAGS CARGO_BUILD_RUSTC_WRAPPER
  CARGO_BUILD_RUSTC_WORKSPACE_WRAPPER CARGO_BUILD_TARGET RUSTUP_TOOLCHAIN)

# Run Charon over the core, from a new target folder so that nothing is reused.
proof_translate::charon() {
  local charon="${1:?charon required}"
  local out="${2:?absolute folder required}"
  local name
  local -a clean=(env)

  log INFO 'running Charon'
  for name in "${PROOF_TRANSLATE_UNSET[@]}"; do
    clean+=(-u "${name}")
  done
  (
    cd -- crates/stats-core
    clean+=("${charon}" cargo --preset=aeneas "--dest-file=${out}/stats_core.llbc")
    clean+=(-- --locked "--target-dir=${out}/cargo")
    "${clean[@]}"
  )
}

# Translate into the given folder. Aeneas must write one file and report nothing amiss.
proof_translate::run() {
  local aeneas="${1:?aeneas required}"
  local charon="${2:?charon required}"
  local out="${3:?absolute folder required}"
  local written
  local -a translate=("${aeneas}" -backend lean -namespace stats_core -no-progress-bar)

  translate+=(-abort-on-error -warnings-as-errors -dest "${out}/lean" "${out}/stats_core.llbc")
  rm -rf -- "${out:?}"
  mkdir -p "${out}/lean"
  proof_translate::charon "${charon}" "${out}"
  log INFO 'running Aeneas'
  "${translate[@]}"
  written="$(find "${out}/lean" -mindepth 1)"
  [[ "${written}" == "${out}/lean/StatsCore.lean" ]] ||
    die 1 'FAIL  Aeneas did not write StatsCore.lean alone; is something opaque?'
}

# Stop if the committed translation is not the one just made, or replace it.
proof_translate::settle() {
  local fresh="${1:?new translation required}"
  local committed="${2:?committed translation required}"
  local update="${3:?true or false required}"
  local changes

  if [[ "${update}" == 'true' ]]; then
    cp -- "${fresh}" "${committed}"
    printf 'note  proofs: wrote %s\n' "${committed}"
    return 0
  fi
  log INFO 'comparing the translations'
  if changes="$(diff -u -- "${committed}" "${fresh}")"; then
    return 0
  fi
  head -n 40 <<< "${changes}"
  printf 'FAIL  the committed translation is stale: run scripts/check-proofs.sh --update\n'
  die 1 'the committed translation is stale'
}
