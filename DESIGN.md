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
- STY-2 (iterator style) was not tried here; see AS-10 below.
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

### AS-10: the hardest proofs (go or no-go)

**Verdict: GO.** A wide multiplication, a wide comparison, an integer square root and the correct rounding of a root were translated by Aeneas and proven in Lean, with no `sorry` and no axiom beyond Lean's own three. The proven code is in the core for AS-14 to keep. The trial used one attempt and no escalation (TOK-8).

The verdict is about feasibility. It does not say that any calculator is proven. It also found a new risk that is larger than the two the ticket named: **Aeneas has no model of the standard sorts**, so AS-19 needs its own.

#### How wide the integers must be

With n at most 100,000 and each value at most 10^12 in size (section 4.3), write D = nΣx² − (Σx)² and N = nΣxy − ΣxΣy. Then D is at most 10^34, and so is the size of N.

| Root | Ratio under the root | Largest number compared |
| --- | --- | --- |
| Standard deviation, p = scale + 2 places | 10^4 D / (n(n−1)), or four times that for 2 sd | 1.6 × 10^39, more than `u128` holds |
| Correlation, p from 6 to 11 places | 10^(2p) N² / (Dx Dy) | 4 × 10^90, or 301 bits |

So `Wide` has five 64-bit limbs, 320 bits. The ratio under the root is at most about 8 × 10^28 for 2 sd and 10^22 for correlation. The theorem `rounded_root_answers` covers both: a numerator of at most 10^90 and a ratio of at most 10^30 always have an answer. **The bounds on D and N are worked out here by hand, not proven.**

#### What is proven

| Theorem | Statement |
| --- | --- |
| `checked_mul_spec` | The product is exact when it is below 2^320, and refused otherwise. |
| `at_most_spec` | The comparison is that of the two numbers. |
| `floor_root_spec` | The answer is the largest t with divisor × t² at most the target; none only when that is 2^128 or more, or the divisor is zero. |
| `floor_root_of_one` | With a divisor of one it is the integer square root. |
| `rounded_root_spec` | The answer is the real square root of the ratio, rounded half to even; none only when four times the numerator needs over 320 bits, or twice the root is 2^128 or more. |
| `RoundsRootHalfEven.unique` | Only one number meets that definition. |
| `rounded_root_answers` | The widths suffice for the sizes above. |

All of them hold for every input of the types, so no panic or overflow is possible in these functions.

#### The design that made it provable

- The five limbs are named fields and multiplication is written out, so it has no loop. It is Horner's rule over one operand's limbs, each step one row of a long multiplication.
- A root is found bit by bit with `while bit != 0` and `bit /= 2`. It needs no wide division, only multiplication and comparison, and every mutant of the loop ends.
- A comparison is a subtraction that keeps only the borrow. An if chain over the limbs would have mutants that no test can catch.

#### How hard each part was

| Part | Difficulty |
| --- | --- |
| Multiplication and comparison | Low once written without loops; `omega` does the carries. |
| Integer square root | Moderate. `loop.spec_decr_nat` with an invariant on the power of two. |
| Rounding and the real square root | Low. Mathlib has what is needed. |
| Writing Rust that both Aeneas and our lints accept | The main cost; see the traps below. |

#### Iterator style (STY-2)

Each construct was translated on its own in a scratch crate. None of that code, and neither slice-sum proof, is in the repository.

| Outcome | Constructs |
| --- | --- |
| Translates and was proven | `while` over an index, `for x in slice`, each summing a slice |
| Translates and type-checks, not proven | `enumerate`, `chunks_exact`, `Vec::push`, `swap`, recursion, `Option::map`, `Option::is_some_and` |
| Translates only as an assumed axiom, which the audit refuses | `fold`, `all`, `windows`, `sort`, `sort_unstable`, `Option::and_then`, `?` on an `Option` |
| Does not translate | `for i in a..b` (`usize` and `u64`), `for` over `rev`, `map` or `filter`, `sum`, `zip`, `max`, `collect` after `map` |

So the core uses `for x in slice` or `while`, and not iterator adapters. STY-1 cannot be followed there.

#### Traps for later tickets

- There is no `for i in 0..n`. In a `while i < n` loop, the mutant `i *= 1` never ends when `i` starts at zero, and a timeout fails the build (MUT-2). Prefer `for x in slice` or `enumerate`, or make the body fail fast.
- `?` has no model. Clippy rejects `let … else { return None }` in its place, so use `match` with a `None` arm.
- A module named like a local variable, such as `root`, breaks the generated Lean. The module is `roots`.
- Clippy rejects `(x % BASE) as u64` for a `u128`, but accepts `(x & LOW) as u64` with a constant mask.
- Lean will not evaluate powers above 2^256 unless `exponentiation.threshold` is raised.

#### What remains unproven, and the risk

| Ticket | Not proven | Risk |
| --- | --- | --- |
| AS-14 | Nothing of this slice. Addition or subtraction, if a calculator needs them; D and N fit in `i128`. | Low |
| AS-19 and later | An ordering of up to 100,000 values, proven sorted and a rearrangement of the input, and fast enough. The median, mode and percentiles need it. | **High: the largest open proof risk** |
| AS-24 | The link from the data to D and n(n−1), and their bounds. | Low |
| AS-25 | The mean plus or minus k times sd is not a pure root. It is (C ± √R) / d and needs a signed rounding; R is below 2^164, so `floor_root` can take 4R. | Moderate |
| AS-26 | The sign, `CONSTANT_SERIES`, and that the result lies in [−1, 1] (Cauchy–Schwarz). | Moderate |

The time the functions take was not measured.

#### Times

| Measure | Value |
| --- | --- |
| The whole proof step, with the cache | about 50 seconds (20 before) |
| Extra Mathlib files for the real square root | 246, about 0.2 GB of cache |
| Mutation test of the whole workspace | 46 seconds, 108 mutants |
| The whole build, every mutant, with caches | 1 minute 46 seconds |
| First run with nothing cached, and the hosted run | not observed |

The translation is now 421 lines, over the 300 of REV-5, as expected of a generated file (DEV-12).
