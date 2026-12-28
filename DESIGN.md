# Design

This file holds only the findings of the trials so far. AS-06 writes the design.

## Trial findings

### AS-09: proof toolchain

Run on 28 December 2026 on an Apple silicon Mac with 8 cores. The toolchain works there: one function of the core, `rounding::divide_half_even` (the rounding of ACC-2), is translated by Charon and Aeneas and proven in Lean.

#### How the proofs run

`scripts/check-proofs.sh`, a step of `scripts/build.sh`, does this in order:

1. It checks that `proofs/` pins the Lean and Aeneas of `config/tools.yaml`, and that both translators report the recorded commits (BLD-5).
2. It translates `crates/stats-core` from a new Cargo target folder and fails unless the result is `proofs/StatsCore/Translated.lean`, byte for byte. `--update` replaces that file.
3. It builds the proofs in a new folder under `target/proofs`, so that no result of ours is reused.
4. It audits them: every module under `proofs/StatsCore` is imported, `#print axioms` is run on each theorem, no axiom beyond `propext`, `Classical.choice` and `Quot.sound` is allowed, and each declaration is sent to the kernel again (GRD-6).

Third-party Lean packages are kept in `target/proof-cache`, under a name made from the toolchain, the Lake file and the manifest. Each run checks that every package is at its pinned commit with no changed or added file. Compiled files inside it are trusted as the Lean toolchain is. The Git hooks build a fresh clone and share the repository's cache.

#### Measurements

| Measure | Value |
| --- | --- |
| First run, with nothing cached | about 3 minutes, plus the download |
| Later runs, the whole proof step | about 20 seconds |
| Cache size | 2.3 GB |
| Lean toolchain | 3.4 GB |
| Theorems audited | 9 written, and 2 that Lean and Aeneas generate |

The hosted runner has fewer cores and no cache, so its first run is its every run. Its time had not been observed when this was written.

#### Findings for the core

- The translation is the same from different folders: the paths in it are relative to the workspace.
- A comment or a moved line changes the source positions in the translation, so it must be refreshed with `--update`.
- Aeneas's model of the signed integer methods has the checked and wrapping operations used here or near them, but no `abs`, `signum`, `unsigned_abs` or `div_euclid` was found in it. Plain arithmetic and comparisons translate well.
- `if`, early `return`, `&&`, `||` and a private helper function all translate. The helper gets its own theorem, which `step*` then uses.
- STY-2 (iterator style) is not tried: AS-10 does that.
- A comparison whose two sides cannot differ in effect leaves a mutant that no test can catch. The function was written without one (MUT-2).
- Aeneas writes one file for a small crate. A larger core needs `-split-files`, and the check must then compare a folder; REV-5's limit on file length does not suit generated files.

#### Findings for the toolchain

- `lake build` passes a proof that has `sorry`, with a warning. Our library makes warnings errors, and the audit still looks for itself.
- A `set_option` can switch kernel checking off for one declaration. Sending every declaration to the kernel again catches it. `leanchecker` also can, but needed a 1.5 GB export and about two minutes, so it is not used.
- elan picks the toolchain from the current folder. Run from elsewhere, it downloaded and used its default. The script names the pinned toolchain outright and refuses to run if it is not installed.
- Lake takes the package folder from the manifest and the Lake file, so both copies are rewritten to point at the cache.
- A release of Aeneas reports its version as a date and a commit; a built checkout reports the commit alone. Each release also holds Charon, so the hosted runner uses the release of the pinned commit.
- Aeneas publishes nightly releases. If it removes the pinned one, the hosted run fails until the pin or the source changes.
- Charon builds a standard library for itself once, in `~/.cache/charon` (88 MB).
