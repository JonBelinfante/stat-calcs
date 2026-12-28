import Lean.Elab.Command
import Lean.Replay

/-!
# Audit of the proofs (GRD-6)

`scripts/check-proofs.sh` writes an `import` line for every module under `StatsCore` above
this file and runs it. It fails if one of those modules declares an axiom, if anything in
them depends on an axiom beyond Lean's own three, or if the kernel rejects a declaration
when it is checked again. It runs `#print axioms` on each theorem, for the log.
-/

open Lean Elab Command

/-- The axioms of Lean itself. -/
def allowedAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

/-- Run `#print axioms` on one theorem, so that the log shows what Lean reports. -/
def printAxioms (decl : Name) : CommandElabM Unit := do
  match Parser.runParserCategory (← getEnv) `command s!"#print axioms {decl}" with
  | .ok syn => elabCommand syn
  | .error message => throwError "FAIL  cannot print the axioms of {decl}: {message}"

run_cmd do
  let env ← getEnv
  let mut constants : Std.HashMap Name ConstantInfo := {}
  let mut imports : Array Import := #[]
  let mut theorems : Array Name := #[]
  let mut faults : Array String := #[]
  for module in env.header.moduleNames, data in env.header.moduleData do
    unless module.getRoot == `StatsCore do continue
    imports := imports ++ data.imports.filter (·.module.getRoot != `StatsCore)
    for decl in data.constNames, info in data.constants do
      constants := constants.insert decl info
      if info matches .axiomInfo _ then
        faults := faults.push s!"FAIL  {module}: {decl} is declared as an axiom"
      for used in ← liftCoreM (collectAxioms decl) do
        unless allowedAxioms.contains used do
          faults := faults.push s!"FAIL  {module}: {decl} depends on the axiom {used}"
      if info matches .thmInfo _ then
        unless decl.isInternalDetail || isPrivateName decl do
          theorems := theorems.push decl
  for decl in theorems do printAxioms decl
  unless faults.isEmpty do throwError m!"{String.intercalate "\n" faults.toList}"
  if theorems.isEmpty then throwError "FAIL  the audit found no theorem"
  -- Send every declaration to the kernel again, so that none added unchecked stands.
  let base ← importModules imports {} (trustLevel := 0)
  discard <| (base.toKernelEnv.replay constants : IO Kernel.Environment)
  logInfo m!"AUDITED {theorems.size} theorems, {constants.size} declarations"
