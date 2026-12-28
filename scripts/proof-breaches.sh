# script-kind: library
# Purpose: Plant breaches of the proofs and require the build to stop for that reason.
# Requires: python3.13
# Depends: scratch

# Proof files that each break one rule without the word the first scan looks for, or with
# it. They are kept here as text; none is in this repository's proofs.
readonly PROOF_BREACH_FALSE=$'theorem planted_false : (1 : Nat) = 2 := by decide\n'
readonly PROOF_BREACH_GAP=$'theorem planted_gap : False := by sorry\n'
readonly PROOF_BREACH_HIDDEN=$'set_option warningAsError false in
theorem planted_hidden : False := sorryAx _ false\n'
readonly PROOF_BREACH_ASSUMED=$'axiom planted_assumed : False\n'
readonly PROOF_BREACH_SMUGGLED=$'import Lean.Elab.Command

open Lean Elab Command in
run_cmd do
  let decl : AxiomVal :=
    { name := `planted_smuggled, levelParams := [], type := mkConst ``False, isUnsafe := false }
  liftCoreM <| addDecl (.axiomDecl decl)\n'
readonly PROOF_BREACH_UNCHECKED=$'import Lean.Elab.Command

open Lean Elab Command in
run_cmd do
  let decl : TheoremVal :=
    { name := `planted_unchecked, levelParams := [],
      type := mkConst ``False, value := mkConst ``True.intro }
  liftCoreM <| withOptions (·.setBool `debug.skipKernelTC true) <| addDecl (.thmDecl decl)\n'
# Edit a copy of the core. Each pair of texts must be found, so that no plant is empty.
readonly PROOF_BREACH_EDIT='
import pathlib, sys
path = pathlib.Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
for old, new in zip(sys.argv[2::2], sys.argv[3::2]):
    if old not in text:
        sys.exit("planted text not found: " + old)
    text = text.replace(old, new)
path.write_text(text, encoding="utf-8")
'

# Add one proof file that nothing imports, and require the build to stop.
proof_breaches::file() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"
  local body="${3:?file content required}"
  local text="${4:?expected text required}"

  log INFO "planting a proof file: ${text}"
  scratch::copy "${work}" "${project}"
  printf '%s' "${body}" > "${work}/copy/proofs/StatsCore/Planted.lean"
  scratch::expect "${work}" fail "${text}"
}

# A false theorem, unfinished proofs, assumptions and a declaration the kernel never saw.
proof_breaches::proofs() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"

  log INFO 'planting proof breaches'
  proof_breaches::file "${work}" "${project}" "${PROOF_BREACH_FALSE}" \
    'FAIL  the proofs do not build'
  proof_breaches::file "${work}" "${project}" "${PROOF_BREACH_GAP}" \
    'FAIL  a proof file has sorry, admit or axiom'
  proof_breaches::file "${work}" "${project}" "${PROOF_BREACH_HIDDEN}" \
    'FAIL  a proof is unfinished'
  proof_breaches::file "${work}" "${project}" "${PROOF_BREACH_ASSUMED}" \
    'FAIL  a proof file has sorry, admit or axiom'
  proof_breaches::file "${work}" "${project}" "${PROOF_BREACH_SMUGGLED}" \
    'planted_smuggled is declared as an axiom'
  proof_breaches::file "${work}" "${project}" "${PROOF_BREACH_UNCHECKED}" \
    "(kernel) declaration type mismatch, 'planted_unchecked'"
}

# The same behaviour written another way leaves the committed translation out of date.
proof_breaches::stale() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"

  log INFO 'planting a stale translation'
  scratch::copy "${work}" "${project}"
  python3.13 -I -c "${PROOF_BREACH_EDIT}" "${work}/copy/crates/stats-core/src/rounding.rs" \
    'divisor % 2 == 0 && quotient % 2 != 0' \
    'quotient % 2 != 0 && divisor % 2 == 0'
  scratch::expect "${work}" fail 'FAIL  the committed translation is stale'
}

# Round half away from zero, with tests that agree and a fresh translation: every check
# but the proof then passes.
proof_breaches::behaviour() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"
  local -a update=(env)
  local aeneas
  local cache

  log INFO 'planting Rust that no longer meets its theorem'
  scratch::copy "${work}" "${project}"
  python3.13 -I -c "${PROOF_BREACH_EDIT}" "${work}/copy/crates/stats-core/src/rounding.rs" \
    'divisor % 2 == 0 && quotient % 2 != 0' \
    'divisor % 2 == 0' \
    'divide_half_even(5, 2), Some(2)' \
    'divide_half_even(5, 2), Some(3)' \
    '(1, 0), (3, 2), (5, 2), (7, 4), (9, 4)' \
    '(1, 1), (3, 2), (5, 3), (7, 4), (9, 5)' \
    '(-1, 0), (-3, -2), (-5, -2), (-7, -4), (-9, -4)' \
    '(-1, -1), (-3, -2), (-5, -3), (-7, -4), (-9, -5)' \
    '(5, 0), (15, 2), (25, 2), (-15, -2), (-25, -2)' \
    '(5, 1), (15, 2), (25, 3), (-15, -2), (-25, -3)'
  aeneas="$(< "${work}/aeneas-path")"
  cache="$(< "${work}/cache-path")"
  update+=("AENEAS_PATH=${aeneas}" "PROOF_CACHE=${cache}")
  update+=("${BASH}" "${work}/copy/scripts/check-proofs.sh" --update)
  if "${update[@]}"; then
    die 1 'the changed rounding was still proven'
  fi
  scratch::expect "${work}" fail 'FAIL  the proofs do not build'
}

# A toolchain that is not the recorded one (BLD-5).
proof_breaches::pins() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"

  log INFO 'planting a wrong pin'
  scratch::copy "${work}" "${project}"
  printf 'leanprover/lean4:v4.0.0\n' > "${work}/copy/proofs/lean-toolchain"
  scratch::expect "${work}" fail 'FAIL  proofs/lean-toolchain is not the recorded'
}

# Run every proof scenario.
proof_breaches::all() {
  local work="${1:?directory required}"
  local project="${2:?repository required}"

  proof_breaches::pins "${work}" "${project}"
  proof_breaches::stale "${work}" "${project}"
  proof_breaches::behaviour "${work}" "${project}"
  proof_breaches::proofs "${work}" "${project}"
}
