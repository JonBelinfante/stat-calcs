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
| AS-19 and later | The order itself is proven and timed (AS-10a below). Still to prove: the sorted-values type and each calculator that reads it. | Low to moderate |
| AS-24 | The link from the data to D and n(n−1), and their bounds. | Low |
| AS-25 | The mean plus or minus k times sd is not a pure root and needs a signed rounding. The route is under AS-10a below. | Moderate |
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

### AS-10a: a proven sort (go or no-go)

**Verdict: GO.** `sorting::sorted`, a merge sort of `i64` numerators, is proven to return its input in ascending order, each value as often as it was given, for every slice. It uses no `sorry` and no axiom beyond Lean's own three. On random input it takes about half of the time estimated for one request, so it is fast enough to carry on, not comfortably fast. The proof took one approach and no escalation. Getting the tactics through took many Lean builds, about a dozen for the last case of the merge loop alone: by builds that is more than the three attempts of TOK-8, by approaches it is one.

#### The design

Two copies of the input swap roles at each level of the recursion, so nothing is allocated per level. The merge makes one turn for each place of the output, so a wrong count gives a wrong answer and not an endless loop. There is no insertion sort for short runs and no shortcut for ordered input: both sides of such a branch sort correctly, so no test could catch its mutants (MUT-2).

#### What is proven about the sort

The theorems are in `proofs/StatsCore/Sorting.lean`.

| Theorem | Statement |
| --- | --- |
| `merge_loop_spec`, `merge_spec` | With runs whose lengths add up to the output's, the output is the merge of the two runs. |
| `ascending_merge` | The merge of two ascending runs is ascending. |
| `sort_into_spec` | Given two slices with the same values, the second is left holding them in ascending order. |
| `sorted_spec` | The answer is ascending and is a permutation of the input. |
| `ascending_unique` | Only one list meets that description. |

So there is no panic, no overflow and no failure to end in the Lean model, for every length, including all up to 100,000.

**Not proven:** that the stack is deep enough (17 levels of recursion at 100,000 values; a unit test sorts that many), that memory can be allocated, and anything about speed. Aeneas models the standard library calls used (`to_vec`, `split_at_mut`, `iter_mut`); those models are trusted, not proven.

#### Findings from the sort

- `for x in &mut slice` translates only as an assumed axiom. `for x in slice.iter_mut()` has a model.
- Recursion, `split_at_mut`, `to_vec` and a loop over `iter_mut` translate and are now proven. A recursive function becomes a `partial_fixpoint`, proven by strong induction on the length.
- The library's `List.merge` and its lemmas give order and permutation. The loop invariant needs only that what is left to merge is the rest of the whole merge.
- In a proof, `simp` did not reduce a `let (a, b) ←` of a finished step. Applying `WP.spec_bind` did.
- All 22 mutants of the sort are caught, and none times out.

#### Speed

Measured on 28 December 2026 by a scratch program, not committed, that calls `stats_core::sorting::sorted` in a release build with Rust 1.101.0, on an Apple M2 with 8 cores, 4 of them performance cores, and 16 GB. Each thread sorts an x and a y array of 100,000 values one after the other, 100 times. The values are spread over ±10^12. Times are milliseconds **for the two sorts**, median and, in brackets, p99.

| Input | 1 thread | 6 threads | 8 threads |
| --- | --- | --- | --- |
| Random | 12.0 (12.5) | 14.7 (19.0) | 17.0 (27.3) |
| Sorted | 4.2 (4.3) | 4.8 (7.2) | 5.5 (12.3) |
| Reversed | 3.2 (3.6) | 3.4 (6.6) | 4.2 (10.2) |
| All equal | 4.2 (4.3) | 4.8 (7.5) | 5.7 (13.5) |
| Ten distinct values | 6.7 (7.0) | 9.1 (16.9) | 9.3 (19.1) |
| Random, standard `sort_unstable`, which Aeneas cannot model | 1.9 (2.1) | 2.3 (5.6) | 2.0 (8.6) |

The Mac was not idle: the one-minute load average was 5 before the run and 6 after it.

The budget is an estimate: VOL-03 allows 5 seconds for 1,000 requests, and with about 6 usable workers that is roughly 30 ms of worker time each, for decoding, hashing, conversion, both sorts and every calculator. The sorts take about 15 ms of it on random input. Nothing else has been measured, so **whether VOL-03 can be met is not known**. Sustained load and heat (PERF-2) were not tested.

If the sort must be faster, the scratch trials, which time **one** random array on one thread, give the order of the choices:

| Sort | Time | Proof |
| --- | --- | --- |
| This design | 6.0 ms | Done |
| A new vector at every node | 8.3 ms | Not attempted |
| Choosing with fewer branches | 5.2 ms, but twice as slow on ordered input | Not attempted |
| Radix sort into 256 buckets, by bytes | 1.3 ms | Not attempted; needs a proof that each pass keeps the earlier order |

#### Memory (PERF-4)

By arithmetic, not measured: a sort of 100,000 values allocates two vectors of 800 kB. One is freed on return and one is the answer. A request's two sorted arrays are therefore 1.6 MB, plus 0.8 MB while sorting. With only 8 workers holding them that is about 20 MB. If all 1,000 requests in flight held their sorted arrays it would be 1.6 GB of the 8 GB, so the service should make them in the worker and drop them with the answer, and any cache of them needs its own limit.

#### The route for the bands (AS-25)

**Checked by reasoning only. Nothing is implemented or proven.** Write S for the sum of the numerators, D = nΣx² − S², and

- P = 100 S (n − 1)
- Q = 10^4 k² D n (n − 1), with k = 1 or 2
- R = n (n − 1)

A band in output units, that is scaled to `scale + 2` places, is (P ± √Q) / R, because P / R = 100 S / n and √Q / R = 100 k √(D / (n (n − 1))).

With r = `floor_root(Q, 1)`:

| Case | Answer |
| --- | --- |
| r² = Q | `divide_half_even(P ± r, R)` |
| Otherwise, mean plus | `divide_half_even(2(P + r) + 1, 2R)` |
| Otherwise, mean minus | `divide_half_even(2(P − r) − 1, 2R)` |

When Q is not a square, √Q lies strictly between r and r + 1. R is even, so every point where the rounding changes, (m + ½) R, is an integer, and none lies between P + r and P + r + 1. The midpoint of that interval therefore rounds as the true value does. Its doubled form is odd, so it cannot tie. Minus is the same in mirror image.

Sizes, with n at most 100,000 and numerators at most 10^12: |P| ≤ 10^24, Q ≤ 4 × 10^48 (162 bits), r ≤ 2 × 10^24, and the doubled numerator is below 10^25. All but Q and r² fit `i128`. Those two need `Wide`: form Q with `checked_mul`, and test r² = Q by comparing wide numbers. AS-25 also needs D ≥ 0 proven before it can be made wide.
