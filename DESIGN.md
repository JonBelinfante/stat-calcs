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

Jon decided on 29 December 2026 that sorting speed is critical but is not to be optimised early. The proven merge sort stays. A rough timing is taken at AS-19, and a timing of a whole request in its own ticket after AS-26. The sort changes only if a timing misses.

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

### AS-11: QUERY through axum

**The method works.** A scratch server using `axum` received `QUERY` requests from `curl` over localhost, over HTTP/1.1 and over HTTP/2 without TLS. Run on 29 December 2026. The server is not in the repository, and no dependency was added to it.

#### What was checked

The client was curl 8.7.1. Each row held for both HTTP versions.

| Case | Result |
| --- | --- |
| A valid body of 1,600,020 bytes: two series of 100,000 doubles and their scales | The server saw `QUERY`; a SHA-256 of the decoded bits of all 200,000 doubles matched the client's |
| The same padded to the trial's limit of 2,000,000 bytes, with and without a length | Accepted |
| 2,000,001 bytes with `Content-Length` | 413, refused from the headers |
| 2,000,001 bytes without a length | 413, once the body passed the limit |
| `GET`, `HEAD`, `POST`, `PUT`, `DELETE`, `PATCH`, `OPTIONS`, `TRACE`, `FOO`, lower-case `query` | 405 with `Allow: QUERY` |
| No content type, or `text/plain` | 415 |
| Another path | 404 |
| A broken protobuf body | 400 |
| An empty body | Decodes, with `x` and `y` both absent |

Over HTTP/1.1, a client that sent `Expect: 100-continue` with an oversized length got 413 without sending the body.

#### Versions and licences

| Crate | Version | Licence |
| --- | --- | --- |
| `axum`, `axum-core` | 0.8.9, 0.5.6 | MIT |
| `http` | 1.6.0 | MIT OR Apache-2.0 |
| `hyper`, `hyper-util` | 1.13.1, 0.1.22 | MIT |
| `h2` | 0.4.21 | MIT |
| `tokio` | 1.55.1 | MIT |
| `prost` | 0.14.6 | Apache-2.0 |
| `sha2` | 0.10.9 (0.11.3 exists; the trial did not use it) | MIT OR Apache-2.0 |
| `matchit`, required by `axum` | 0.8.4 | MIT AND BSD-3-Clause |
| `unicode-ident`, required by macros of `tokio` and `prost` | 1.0.27 | (MIT OR Apache-2.0) AND Unicode-3.0 |

**`cargo deny` fails this dependency tree on licences** with the repository's `deny.toml`, because of the last two rows (BSD-3-Clause and Unicode-3.0). Its advisory, ban and source checks passed, and `cargo audit` reported no vulnerability. So AS-17 cannot add `axum` until Jon decides (DEV-16). The other crates of DEP-2, among them `rustls` and what it depends on, were not checked.

#### What AS-17 needs to know

- `http` has `Method::QUERY`, but `axum` 0.8.9 has no `MethodFilter` for it: the conversion fails, and there is no `query()` route. The trial routed the path with `any` and compared the method itself. It then has to set `Allow: QUERY` on the 405 itself.
- Take the whole `Request`, so that method, content type and declared length are judged before the body is read (LIM-3).
- `axum`'s default body limit is 2,097,152 bytes and applies to extractors such as `Bytes`: one accepted 2,000,001 bytes. Reading the body with `to_bytes` and an explicit limit enforced 2,000,000 (DEV-17).
- A request without `Content-Length` needs the limit on the read, not only on the header.
- **An early refusal can be lost.** Over HTTP/1.1, when the server answered 413 and left the body unread, the client sometimes got a connection reset in place of the status: 2 of 200 in one run, 1 of 1,000 in another. With the rest of the body read and thrown away after the answer, 1,000 of 1,000 got the 413. None of 200 was lost over HTTP/2. This shows that resets can happen. It does **not** show that reading the rest prevents them, since 1 lost in 1,000 against none could easily be chance. AS-17 must test that with many more requests. The same may affect 401, 429 and 503 (LIM-3, RET-1).
- An empty body is valid protobuf, so the validator must reject missing series.
- `protoc` is not installed. The trial wrote the messages in Rust with `prost` derives. API-3 wants a `.proto` file, so AS-07 or AS-17 must choose how the two are kept the same.
- A browser on another origin would send an `OPTIONS` preflight, which gets 405. The Swagger UI page of API-6 is static. If it is to send live requests, the service would have to answer that preflight, which SPEC.md does not mention; AS-07 should decide.

#### RFC 10008

The text was read from the RFC Editor.

| Section | What it asks of a server | Trial |
| --- | --- | --- |
| 2 | It must fail a request whose `Content-Type` is missing or does not match the content | Missing and wrong types refused; a wrong body with the right type got 400 |
| 2.1 | Inconsistent content and metadata must get a 4xx. It suggests 400 for no media type, 415 for an unsupported one, 422 for content that cannot be processed, and 406 for an `Accept` it cannot meet | 415 and 400 tried; 422 and 406 not tried (DEV-17) |
| 2 | `QUERY` is safe and idempotent | Nothing to test in the trial |
| 2.7 | A cache's key must include the content and its metadata | Not tested; the result cache of IDM-2 is inside the service |
| 2.3 to 2.6, 2.8 | `Location`, redirects, conditional and range requests | Read; the specification asks for none |
| 3 | `Accept-Query` may announce the media types | Optional; not sent |
| 4 | A URI made for a query or result should not contain sensitive content | None is made |

#### One timing

One largest valid request (1,600,020 bytes) at a time, 200 of them after one warm-up, in a release build with the profile of PERF-6 and Rust 1.101.0, on an Apple M2. Times are milliseconds, median and, in brackets, p99.

| Measure | HTTP/1.1 | HTTP/2 |
| --- | --- | --- |
| Server: handler start to whole body read | 1.08 (1.18) | 1.41 (1.61) |
| Server: protobuf decoding of both arrays | 0.44 (0.48) | 0.43 (0.45) |
| Client: whole exchange, with a new connection | 6.45 (7.27) | 6.84 (7.13) |

The Mac was not idle: the one-minute load average was about 3, and client and server shared it. Nothing else in a request was measured: no TLS, hashing, validation, conversion or calculation, although the whole exchange includes the trial's own hash of the decoded values. The server's read time starts after the headers, when some of the body may already have arrived. Concurrency, TLS, timeouts and memory under load were not tested.

### AS-11b: weather data

**The data exists and has no gaps. Using it as the specification says needs decisions from Jon (DEV-18 to DEV-21).** Run on 29 December 2026, from about 00:59 to 01:01 UTC. No key, account or sign-up was used. No data or script is committed; the samples are temporary and AS-11a downloads them again.

#### What was downloaded

| Source | Request | SHA-256 of what was received |
| --- | --- | --- |
| Open-Meteo, London N2 | <https://historical-forecast-api.open-meteo.com/v1/forecast?latitude=51.59&longitude=-0.17&start_date=2024-01-01&end_date=2025-12-31&hourly=temperature_2m&models=ukmo_uk_deterministic_2km&timezone=UTC> | `6ee6db72062ec1277044a1be911324ea64cd10199ac4dfe20460602cfb4c0491` |
| The same with `&elevation=nan` | as above | `a6e9578efc457f83f3255dd6d9240aba0ee9d493660c2bafe28a2ba18d7ec23f` |
| Meteostat, station 03772 | <https://data.meteostat.net/hourly/2024/03772.csv.gz> | `1342f5afdaae000aec233dee69ed38226e178cdccee427f70f9d2c770fa2790c` |
| Meteostat, station 03772 | <https://data.meteostat.net/hourly/2025/03772.csv.gz> | `4fc697dceab438a45e9ac08eb7131d33ce2db1b9ee3bd3013b3a021dba115eff` |
| Meteostat station record | <https://raw.githubusercontent.com/meteostat/weather-stations/master/stations/03772.json> | `5679b2058346f12e26831d85eb211f985fc8f7153d5c7827eafae8cfc3275265` |

The Open-Meteo hashes cover a field that changes from run to run (`generationtime_ms`), so a new download will not match them.

Both years were downloaded whole rather than sampled, because each source takes only one or two small requests. The latitude and longitude for N2 are the builder's choice and were not checked against a postcode source (DEV-20). Open-Meteo answered for the point 51.584, -0.1559143. Station 03772 is named "London Heathrow Airport" (ICAO `EGLL`).

#### Coverage, gaps and decimal places

The N2 columns are the default, elevation-adjusted download.

| Measure | N2 2024 | N2 2025 | Heathrow 2024 | Heathrow 2025 |
| --- | --- | --- | --- | --- |
| Hours, expected and found | 8,784 | 8,760 | 8,784 | 8,760 |
| Missing or empty | 0 | 0 | 0 | 0 |
| Decimal places, every value | 1 | 1 | 1 | 1 |
| Lowest and highest, °C | -4.4, 32.2 | -4.1, 33.4 | not measured | not measured |
| Values written `-0.0` | 2 | 11 | not counted | not counted |

- Every date has 24 hours in both years, and no N2 day is constant. So the showcase has all 365 comparisons of WX-2, with no date left out under WX-3.
- The download with `elevation=nan` also has no missing hour, one decimal place throughout, no constant day and no `-0.0`. It ranges from -4.3 to 32.4 °C in 2024 and from -4.0 to 33.6 °C in 2025.
- The scale of WX-4 is 1 for this download. AS-11a must still read the values as text and check it.
- `-0.0` occurs. As a scaled integer it is 0, so AS-11a and later tickets must not treat the sign of the text as meaningful.

#### Elevation adjustment

By default Open-Meteo adjusts the temperature from the model's grid cell to the height of the point, taken from a 90 m elevation model (94 m here). Its forecast documentation, <https://open-meteo.com/en/docs>, says: "If &elevation=nan is specified, downscaling will be disabled". With it disabled the reported height was 76 m, and every one of the 17,544 hours differed: the default was 0.1 or 0.2 °C lower. So the default values are not the raw UKV output (DEV-20).

#### Heathrow source

Each Meteostat value names its provider. Its page says the yearly files include "model data as substitute for missing observations".

| `temp_source` | Hours 2024 | Hours 2025 |
| --- | --- | --- |
| `isd_lite` (NOAA) | 8,397 | 5,629 |
| `dwd_poi` (DWD) | 381 | 3,125 |
| `metar` | 6 | 5 |
| `dwd_mosmix` (a forecast model) | 0 | 1 (12 March 21:00) |

AS-40b, which owns WX-7, must leave out `dwd_mosmix` hours, so that a model is not compared with a model (DEV-21). The `metar` values seen were whole degrees written with `.0`, so one decimal place in the text does not mean 0.1 °C precision for them. That `dwd_poi` values are station observations was not checked against DWD's own documentation.

A first look, not the comparison of WX-7: on the 15th of January, April, July and October (96 hours each year), the N2 estimate minus the Heathrow value averaged -0.54 °C in 2024 and -0.55 °C in 2025, with a largest difference of 3.8 °C and 2.6 °C. N2 and Heathrow are different places, so this is not a measure of the model's error alone.

#### Terms

The quotations were copied from the pages' text on 29 December 2026.

- **Open-Meteo**, <https://open-meteo.com/en/terms>: "You may only use the free API services for non-commercial purposes." The limit is under 10,000 calls a day, and "Undisclosed research at commercial entities" is given as commercial use. <https://open-meteo.com/en/pricing>: "Use the free tier for evaluation and prototyping." The terms say that using the free API agrees to them (DEV-19).
- **Licence of this data**, <https://open-meteo.com/en/docs/ukmo-api>: "UK Met Office data is provided under the CC BY-SA 4.0 licence. Therefore, any derived products from this data should also be redistributed under the same or a compatible licence. Typically, Open-Meteo provides data under CC BY 4.0." <https://registry.opendata.aws/met-office-uk-deterministic/> also gives CC BY-SA for the Met Office's own UKV data. Open-Meteo's general licence page, <https://open-meteo.com/en/licence>, says "API data are offered under Attribution 4.0 International (CC BY 4.0)", and the same page lists the source "UK Met Office (CC-BY-SA Licence)". This differs from WX-8 (DEV-18).
- **Attribution**, <https://open-meteo.com/en/licence>: "You must give appropriate credit, provide a link to the licence, and indicate if changes were made." and "You must include a link next to any location Open-Meteo data are displayed".
- **Meteostat**, <https://meteostat.net/docs/license>: "This data is published under the terms of the Creative Commons Attribution 4.0 International (CC BY 4.0) license." and "You must give credit to Meteostat and its meteorological data providers." <https://meteostat.net/docs/terms>: "By accessing or using the services, you signify your agreement to these terms." No restriction on this use was found, so WX-7 keeps Meteostat. The terms of NOAA, DWD and the METAR providers were not read.

#### MIDAS Open, the fallback of WX-7

Not needed, and no data file was downloaded. Version 202607 lists Heathrow (station 00708) with files up to 2025 (<https://data.ceda.ac.uk/badc/ukmo-midas-open/data/uk-hourly-weather-obs/>), under the Open Government Licence v3. A request for a data file's headers was redirected to a login, so using it would need Jon to register a CEDA account.

#### Not checked

- Whether Open-Meteo's archive returns the same values on a later day. WX-8 and DAT-2 rest on the saved copy.
- Any value against a second copy of the UKV data.
