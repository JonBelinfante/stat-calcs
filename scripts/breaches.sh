# script-kind: library
# Purpose: Plant breaches of the quality and security gates and require the build to stop.
# Requires: base64 cargo grep head mkdir rm
# Depends: proof_breaches scratch

# Planted Rust, kept in pieces for the scenarios below.
readonly BREACH_HEAD=$'\n/// Planted breach.\n#[must_use]\npub fn planted'
readonly BREACH_ADD=$'(value: u8) -> u8 {\n    value.wrapping_add(1)\n}\n'
readonly BREACH_BRANCH=$'(value: u8) -> u8 {\n    if value > 1 { 7 } else { 3 }\n}\n'
readonly BREACH_LOOP_START=$'() -> u32 {\n    let mut count = 1;\n    while count < 1000 {\n'
readonly BREACH_LOOP_END=$'        count += 1;\n    }\n    count\n}\n'
readonly BREACH_TEST=$'\n#[cfg(test)]\nmod tests {\n    #[test]\n    fn calls() {\n        '
readonly BREACH_END=$';\n    }\n}\n'
# A test that runs the planted function and checks nothing.
readonly BREACH_WEAK="${BREACH_TEST}let _ = super::planted(2)${BREACH_END}"

# Commit everything in a scratch copy, with no signing, hooks or real identity. The commit
# may be empty, so that a scenario does not depend on whether the real tree is clean.
breaches::commit() {
  local copy="${1:?copy required}"
  local -a git=(git -C "${copy}" -c user.name=planted -c user.email=planted@example.invalid)

  log INFO "committing in ${copy}"
  git+=(-c commit.gpgsign=false -c core.hooksPath=/dev/null)
  "${git[@]}" add --all
  "${git[@]}" commit --quiet --allow-empty --message planted
}

# QUA-1: a function no test calls, then a line with only one of its two sides tested.
breaches::coverage() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"
  local library="${work}/copy/crates/stats-core/src/lib.rs"

  log INFO 'planting coverage breaches'
  scratch::copy "${work}" "${project}"
  printf '%s%s' "${BREACH_HEAD}" "${BREACH_ADD}" >> "${library}"
  scratch::expect "${work}" fail 'coverage is below 100%'
  scratch::copy "${work}" "${project}"
  printf '%s%s' "${BREACH_HEAD}" "${BREACH_BRANCH}" >> "${library}"
  printf '%sassert_eq!(super::planted(2), 7)%s' "${BREACH_TEST}" "${BREACH_END}" >> "${library}"
  scratch::expect "${work}" fail 'coverage is below 100%'
}

# QUA-1: code that asks to be left out of the measurement.
breaches::exclusion() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"
  local library="${work}/copy/crates/stats-core/src/lib.rs"

  log INFO 'planting a coverage exclusion'
  scratch::copy "${work}" "${project}"
  printf '\n// #[coverage(off)]\n' >> "${library}"
  scratch::expect "${work}" fail 'a coverage exclusion needs a stated reason'
}

# QUA-4: eight decisions give a complexity of 9.
breaches::complexity() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"
  local library="${work}/copy/crates/stats-core/src/lib.rs"
  local step

  log INFO 'planting a complex function'
  scratch::copy "${work}" "${project}"
  {
    printf '%s(value: u8) -> u8 {\n    let mut total = 0;\n' "${BREACH_HEAD}"
    for step in 1 2 3 4 5 6 7 8; do
      printf '    if value > %s {\n        total += 1;\n    }\n' "${step}"
    done
    printf '    total\n}\n'
  } >> "${library}"
  scratch::expect "${work}" fail 'complexity over 8'
}

# MUT-1 and MUT-2: a weak test in each crate, then a mutant that never ends.
breaches::mutants() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"
  local crate
  local library

  log INFO 'planting mutants'
  for crate in stats-core stats-server; do
    scratch::copy "${work}" "${project}"
    library="${work}/copy/crates/${crate}/src/lib.rs"
    printf '%s%s%s' "${BREACH_HEAD}" "${BREACH_ADD}" "${BREACH_WEAK}" >> "${library}"
    scratch::expect "${work}" fail '2 survived'
  done
  scratch::copy "${work}" "${project}"
  library="${work}/copy/crates/stats-core/src/lib.rs"
  printf '%s%s%s' "${BREACH_HEAD}" "${BREACH_LOOP_START}" "${BREACH_LOOP_END}" >> "${library}"
  printf '%sassert_eq!(super::planted(), 1000)%s' "${BREACH_TEST}" "${BREACH_END}" >> "${library}"
  scratch::expect "${work}" fail '1 timed out'
}

# MUT-3: weak code in a new file is tested while uncommitted and since the commit before.
breaches::changed() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"
  # Not the core: new code there would also have to be translated before the build passed.
  local source="${work}/copy/crates/stats-server/src"

  log INFO 'planting mutants in changed code'
  scratch::copy "${work}" "${project}"
  breaches::commit "${work}/copy"
  printf '\n/// Planted breach.\npub mod planted;\n' >> "${source}/lib.rs"
  printf '//! Planted breach.\n%s%s%s' "${BREACH_HEAD}" "${BREACH_ADD}" "${BREACH_WEAK}" \
    > "${source}/planted.rs"
  scratch::expect "${work}" fail '2 survived' -- --mutants-since HEAD
  breaches::commit "${work}/copy"
  scratch::expect "${work}" pass 'no changes since HEAD' -- --mutants-since HEAD
  scratch::expect "${work}" fail '2 survived' -- --mutants-since HEAD~1
}

# DEP-4 and OSS-2: a vulnerable package in the lock file, then a dependency under the GPL.
breaches::dependencies() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"
  local manifest="${work}/copy/crates/stats-core/Cargo.toml"
  local line
  local index

  log INFO 'planting dependency breaches'
  # The registry's address is the one deny.toml allows.
  line="$(grep '^allow-registry' "${project}/deny.toml")"
  index="${line#*\"}"
  index="${index%\"*}"
  scratch::copy "${work}" "${project}"
  printf '\n[[package]]\nname = "time"\nversion = "0.1.40"\nsource = "%s"\n' "registry+${index}" \
    >> "${work}/copy/Cargo.lock"
  scratch::expect "${work}" fail 'RUSTSEC-'
  scratch::copy "${work}" "${project}"
  mkdir -p "${work}/planted-dep/src"
  printf '[package]\nname = "planted"\nversion = "0.1.0"\nedition = "2024"\n' \
    > "${work}/planted-dep/Cargo.toml"
  printf 'license = "GPL-3.0-only"\npublish = false\n' >> "${work}/planted-dep/Cargo.toml"
  printf '//! Planted breach.\n' > "${work}/planted-dep/src/lib.rs"
  printf '\n[dependencies]\nplanted = { path = "../../../planted-dep" }\n' >> "${manifest}"
  cargo generate-lockfile --offline --quiet --manifest-path "${work}/copy/Cargo.toml"
  scratch::expect "${work}" fail 'GPL-3.0'
}

# Print a made-up PEM block of one kind; it is never written in this repository.
breaches::pem() {
  local kind="${1:?kind required}"
  local dashes='-----'
  local body

  body="$(head -c 96 /dev/urandom | base64)"
  printf '%sBEGIN %s%s\n%s\n%sEND %s%s\n' \
    "${dashes}" \
    "${kind}" \
    "${dashes}" \
    "${body}" \
    "${dashes}" \
    "${kind}" \
    "${dashes}"
}

# OSS-3: a key and a certificate in the files, a key file, and a key only in the history.
breaches::secrets() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"
  local planted="${work}/copy/planted.txt"

  log INFO 'planting secrets'
  scratch::copy "${work}" "${project}"
  breaches::pem 'RSA PRIVATE KEY' > "${planted}"
  scratch::expect "${work}" fail 'RuleID:      private-key'
  breaches::pem 'CERTIFICATE' > "${planted}"
  scratch::expect "${work}" fail 'RuleID:      certificate'
  scratch::copy "${work}" "${project}"
  printf 'planted' > "${work}/copy/planted.p12"
  scratch::expect "${work}" fail 'key or certificate file'
  scratch::copy "${work}" "${project}"
  breaches::pem 'RSA PRIVATE KEY' > "${planted}"
  breaches::commit "${work}/copy"
  rm -- "${planted:?}"
  breaches::commit "${work}/copy"
  scratch::expect "${work}" fail 'a secret was found in the history'
}

# GRD-10: a lifecycle guardrail that stops finding something fails the build.
breaches::process() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"
  local file="${work}/copy/scripts/process_tickets.py"
  local text

  log INFO 'weakening a lifecycle guardrail'
  scratch::copy "${work}" "${project}"
  text="$(< "${file}")"
  # A departure always has a number, so PRC-9 no longer asks for a decision.
  printf '%s\n' "${text/row.decided()/row.number}" > "${file}"
  scratch::expect "${work}" fail 'PRC-9 DEV-1 was not caught'
}

# GRD-10: a verdict record check that accepts anything fails the build.
breaches::verdicts() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"
  local file="${work}/copy/scripts/verdict_record.py"
  local text
  local held='return field_problems(record, expected) + attempt_problems(record)'

  log INFO 'weakening the verdict record check'
  scratch::copy "${work}" "${project}"
  text="$(< "${file}")"
  printf '%s\n' "${text/"${held}"/return []}" > "${file}"
  scratch::expect "${work}" fail 'build stopped at step verdicts'
}

# Run every gate scenario.
breaches::all() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"

  breaches::coverage "${work}" "${project}"
  breaches::exclusion "${work}" "${project}"
  breaches::complexity "${work}" "${project}"
  breaches::mutants "${work}" "${project}"
  breaches::changed "${work}" "${project}"
  breaches::dependencies "${work}" "${project}"
  breaches::secrets "${work}" "${project}"
  breaches::process "${work}" "${project}"
  breaches::verdicts "${work}" "${project}"
  proof_breaches::all "${work}" "${project}"
}
