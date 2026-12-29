# Trace

Each requirement, the design element that meets it, its test or proof, and the latest result. A result says only what was observed (ART-11). Rows are added ticket by ticket.

`DESIGN.md` holds only trial findings so far, so the design element is the file that meets the requirement.

## Requirements

| ID | Design element | Test or proof | Latest result |
| --- | --- | --- | --- |
| BLD-1 | Git remote on GitHub; Cargo workspace; `scripts/build.sh` | `scripts/build.sh` | Partly met (AS-09): one command checks the set-up, the standards, secrets, the command guard, the Git hooks, dependencies and complexity, then formats, lints, builds, tests, measures coverage, tests mutants, translates and proves, and documents. There is nothing to validate yet. |
| DEP-3 | `Cargo.lock`, `rust-toolchain.toml` (1.101.0) | `cargo build --locked` | Met (AS-01) |
| PRJ-1 | Root `Cargo.toml`, `crates/stats-core`, `crates/stats-server` | `cargo build --locked`; inspection of the manifests | Met for versions and lints (AS-01). There are no dependencies to declare yet. |
| PRJ-2 | `src/lib.rs` in each crate; thin `src/main.rs` in `stats-server` | Inspection | Met (AS-01): the crates hold no logic yet. |
| PRJ-3 | Crate layout | `cargo test` | One integration test, in `crates/stats-server/tests` (AS-03). There are no benchmarks or examples yet. |
| PRJ-4 | Crate documentation; `missing_docs` denied | `cargo doc --locked --no-deps` with `-D warnings`; `cargo test` runs the examples | Met (AS-10) for what exists: each public item is documented, and the main functions have runnable examples. |
| PRJ-5 | `rustfmt.toml`, `clippy.toml`, `rust-toolchain.toml`; edition 2024 | `cargo fmt --check`, `cargo clippy` | Files and edition met (AS-01). The public API has not been reviewed against the API Guidelines. |
| SET-1 | `SETUP.md`, `START.md` | Signed tag `setup-complete` | Met: the tag verifies and its report ends `RESULT PASS` (checked in AS-01). The report was not rerun. |
| SET-2 | `SETUP.md` | Review during AS-01 | No correction needed by anything seen in AS-01. The steps were not rerun, and the file says it has not been run on a clean Mac. |
| SET-3 | `scripts/verify-setup.sh`, `scripts/setup-checks.sh`, `scripts/runtime.sh`, `NOTICE` | Signed tag `setup-complete` | Partly met: the script passed and Jon signed. `NOTICE` names `runtime.sh` as third-party and says Claude wrote `verify-setup.sh` (DEV-1). The signature was for the single file; Jon's run of the split script of AS-10b passed on 29 December 2026, not signed again (DEV-4). The locked record does not exist until AS-04a. |
| QUA-2 | Root `Cargo.toml` lints; `format` and `lint` steps of `scripts/build.sh` | `scripts/build.sh` | Met (AS-02): both steps pass, with `clippy::pedantic` denied. |
| QUA-3 | `unsafe_code = "forbid"` and the Clippy lints in `Cargo.toml`; the same four forbidden again in the `lint` step of `scripts/build.sh`; `clippy.toml` | `scripts/test-checks.sh` plants `unsafe`, `unwrap`, `expect`, `panic!`, an `allow` attribute and a crate without the workspace lints | Met (AS-02): each stopped the build, and `unwrap`, `expect` and `panic!` in a test module passed. |
| DEP-5 | `scripts/check-tools.sh` | `scripts/test-checks.sh`: plugin missing, disabled and wrong version | Met (AS-02). |
| DEP-6 | `scripts/check-tools.sh` | As DEP-5, and an altered checker file | Met (AS-02): each stopped the build with a message. |
| DEP-7 | `scripts/check-standards.sh`, `scripts/pre-commit.sh` | `scripts/test-checks.sh` plants a bad file of each language | Partly met (AS-04): it blocks in the build command, which the commit hook runs. There is no full gate yet (LOC-4). |
| DEP-8 | `SETUP.md` step 4 | `scripts/check-tools.sh` compares the built and installed checker files with the published checksums | Met (AS-02) as far as the files show: the checksums match. How the clone was made was not observed. |
| DEP-9 | `config/tools.yaml`, `scripts/check-tools.sh` | `scripts/test-checks.sh`: tool missing, wrong version, entry removed | Met (AS-02) for the listed tools. The secret scanner is not yet named in `DESIGN.md` (DEV-3). |
| BLD-5 | `config/tools.yaml`, `rust-toolchain.toml`, `proofs/lean-toolchain`, `proofs/lakefile.toml`, `proofs/lake-manifest.json`, `scripts/proof-pins.sh` | `scripts/check-tools.sh`; `scripts/check-proofs.sh`; `scripts/test-checks.sh` plants a wrong Lean pin | Met (AS-09): the Rust, Lean, Aeneas and Charon versions are pinned, and the build compares the proof project and the translators' reported commits with the record. |
| SCR-6 | Version guard in each script; `bash` in `config/tools.yaml` | `scripts/check-tools.sh` | Met (AS-02) with Bash 5.3.20. |
| TOK-4 | `scripts/build.sh` | Output seen in `scripts/test-checks.sh` | Met for the build (AS-02): a line for each step, or the first failure lines, with full logs in `target/build-logs`. |
| QUA-1 | `scripts/check-coverage.sh` | `scripts/test-checks.sh` plants an untested function and a branch with one side tested | Met (AS-10a): 100% of 47 functions, their lines and regions, and no branch missed. The plants failed in AS-03, as did a `coverage(off)` attribute. Branches are reported from `nightly-2026-11-25` (DEV-6). |
| QUA-4 | `scripts/check-complexity.sh` | `scripts/test-checks.sh` plants a function of complexity 9 | Met (AS-03) for Rust and Python, which is what QUA-4 covers as signed in `spec-approved-4` (DEV-7). |
| DEP-4 | `scripts/check-dependencies.sh`, `.github/workflows/audit.yml` | `scripts/test-checks.sh` adds a vulnerable package to the lock file | Partly met (AS-04): it runs on every build and the plant failed. The scheduled run is written but has not run: GitHub starts it only after the merge. There are no external dependencies yet. |
| OSS-2 | `deny.toml`, `scripts/check-dependencies.sh` | `scripts/test-checks.sh` adds a dependency under GPL-3.0 | Met (AS-03): the plant failed. MIT and Apache-2.0 are allowed. |
| OSS-3 | `scripts/check-secrets.sh`, `config/gitleaks.toml` | `scripts/test-checks.sh` plants a key, a certificate, a `.p12` file and a key that is only in the history | Met (AS-03): each failed, and the repository's files and history are clean. A scanner finds only what its rules describe. |
| MUT-1 | `scripts/check-mutants.sh`, over the whole workspace | `scripts/test-checks.sh` plants a weak test in each crate | Met for what exists: 130 mutants in the workspace, 123 caught, 7 that do not build, none surviving or timed out (AS-10a). The validator, translator, cache and scheduler are not written yet. |
| MUT-2 | `scripts/check-mutants.sh` | `scripts/test-checks.sh` plants a surviving mutant and one that never ends | Met (AS-03): both failed. No exclusion is allowed: the configuration file is ignored and skip attributes are rejected. |
| MUT-3 | `scripts/build.sh`, `scripts/pre-commit.sh`, `scripts/pre-push.sh` | `scripts/test-checks.sh`: changed code before and after its commit; `scripts/test-hooks.sh`: what each hook asks of the build | Met (AS-04) for commits and pushes. The release run comes later. |
| BLD-2 | `scripts/pre-commit.sh`, `scripts/commit-msg.sh`, `scripts/pre-push.sh`, `scripts/hook.sh`, `scripts/install-hooks.sh` | `scripts/test-hooks.sh`: staged, partly staged, untracked and pushed breaches, a commit on `main`; a commit with no record, another message, changed content or no `commit-msg` hook; a push of an unjudged or reworded commit, on its own or under a judged one | Partly met (AS-04a2): a commit and a push need the scripts and the agents' saved pass (DEV-30). The BLD-6 run over earlier commits is AS-04a3. |
| BLD-3 | `.github/workflows/checks.yml`, `scripts/install-hosted-tools.sh`, `scripts/check-hosted-tools.sh` | The `build-and-test` job | Met for the scripts (AS-04), with the differences of DEV-8 and DEV-10: the `build-and-test` job runs on GitHub and `main` requires it (rule read on 29 December 2026). |
| BLD-7 | `.claude/settings.json`, `scripts/guard_command.py` and its libraries, `scripts/pre-push.sh` | `scripts/check_guard.py`, `scripts/test-hooks.sh` | Met (AS-04): the rule on `main` requires a pull request and `build-and-test`, applies to administrators and refuses force pushes and deletion (read on 29 December 2026). The guard refused a merge the builder attempted. These are barriers, not proof. |
| REV-7 | `docs/REVIEW-CHECKLIST.md`, `scripts/agents/` | Inspection | Partly met (AS-04a2): both agents are told to use the checklist. The final review does not exist yet. |
| ACC-2 | `crates/stats-core/src/rounding.rs`, `crates/stats-core/src/roots.rs` | `divide_half_even_rounds` and `divide_half_even_refuses` in `proofs/StatsCore/Rounding.lean`; `rounded_root_spec` in `proofs/StatsCore/Roots.lean`; unit tests | Partly met (AS-10): rounding an `i128` quotient, and the square root of a ratio of wide integers, half to even is proven for every input. No result is output yet, and nothing uses either function. |
| REV-6 | `proofs/StatsCore/*.lean` | Inspection | Met (AS-10a) for the theorems there are: each has a plain English statement above it. No agent has checked them yet (AS-04a). |
| GRD-6 | `scripts/check-proofs.sh`, `scripts/proof-build.sh`, `proofs/Audit.lean` | `scripts/test-checks.sh` plants a false theorem, `sorry`, a hidden `sorryAx`, two axioms and a declaration the kernel never checked | Met for what exists (AS-10a): 41 written theorems build; they and the generated ones, 86 in all, depend on no axiom beyond `propext`, `Classical.choice` and `Quot.sound`, shown by `#print axioms`. `verify-release.sh` does not exist yet. |
| DEP-1 | `crates/stats-core/Cargo.toml`, `crates/stats-core/src/wide.rs` | `checked_mul_spec` and `at_most_spec` in `proofs/StatsCore/Wide.lean`; inspection of the manifest | Partly met (AS-10): the core has no dependencies, and its own wide multiplication and comparison are proven. AS-14 adds any other operation a calculator needs. |
| CAL-2 | `crates/stats-core/src/sorting.rs` | `sorted_spec` in `proofs/StatsCore/Sorting.lean`; unit tests | Not yet met (AS-10a): the sort that the order-based values will share is proven for every input. No sorted-values type or calculator exists. |
| PERF-4 | `crates/stats-core/src/sorting.rs` | Arithmetic in `DESIGN.md`, AS-10a | Not yet tested (AS-10a): the sort's allocations are worked out, not measured. |
| STY-2 | `DESIGN.md`, AS-10 and AS-10a findings | A scratch crate for each construct, not committed | Met for the trials (AS-10, AS-10a): what translates is recorded, and the core uses `while`, `for` over `iter_mut()` and recursion. |
| PRC-1 | `scripts/process_stages.py`, run by `scripts/check_process.py` from the Git hooks | `scripts/check_process_cases.py`: `early_code`, `no_proto` | Not checkable yet: no calculator has been committed. (AS-04a1) |
| PRC-2 | `scripts/process_tickets.py`, run by `scripts/check_process.py` from the Git hooks | `scripts/check_process_cases.py`: `early_feature` | No finding in the log. Not checkable in full: GitHub Issues are not read until they exist (AS-08a). (AS-04a1) |
| PRC-3 | `scripts/process_tickets.py`, run by `scripts/check_process.py` from the Git hooks | `scripts/check_process_cases.py`: `early_start` | No finding in the log. Not checkable in full: GitHub Issues are not read until they exist (AS-08a). (AS-04a1) |
| PRC-4 | `scripts/process_tickets.py`, run by `scripts/check_process.py` from the Git hooks | `scripts/check_process_cases.py`: `skipped_state` | Fails on history: changes of state with one time (DEV-26). (AS-04a1) |
| PRC-5 | `scripts/process_verdicts.py`, `scripts/verdict_record.py`, run by `scripts/check_process.py` from the Git hooks | `scripts/check_process_cases.py`: `failed_verdict`, `no_verdicts`, `unscripted`, `other_message`, `missing_record`, `stray_record` | Not checkable yet: the commits before AS-04a2 have no record (AS-04a3). A record that is there must pass. (AS-04a2) |
| PRC-6 | `scripts/process_commits.py`, run by `scripts/check_process.py` from the Git hooks | `scripts/check_process_cases.py`: `no_requirements`, `too_long`, `second_commit`, `no_ticket`, `no_trace`, `no_test`, `long_fuzz`, and the pending commit | Fails on history (DEV-24, DEV-25). No commit is over REV-1's lines. (AS-04a1) |
| PRC-7 | `scripts/process_stages.py`, run by `scripts/check_process.py` from the Git hooks | `scripts/check_process_cases.py`: `late_calculator`, `no_inputs`, `early_comparison` | Not checkable yet: there is no model (AS-40a). (AS-04a1) |
| PRC-8 | `scripts/process_commits.py`, run by `scripts/check_process.py` from the Git hooks | `scripts/check_process_cases.py`: `lost_commit`, `forced_push` | Fails on history (DEV-27). GitHub's activity record, fetched by hand on 29 December 2026 (27 entries), shows no force push; nothing fetches it in the hooks. (AS-04a1) |
| PRC-9 | `scripts/process_tickets.py`, run by `scripts/check_process.py` from the Git hooks | `scripts/check_process_cases.py`: `undecided`, `no_reason` | Fails: departures await Jon. (AS-04a1) |
| GRD-10 | The planted breaches of each gate | `scripts/check_process_cases.py` and `scripts/check_verdict_cases.py`, steps of the build; `scripts/test-checks.sh` | Partly met (AS-04a2): PRC-1 to PRC-9 and the verdict record check each fail on a planted breach. The other guardrails of section 13 come with AS-04a4 (DEV-29). Nothing on GitHub runs PRC-1 to PRC-9 on the real history: only the local hooks do, until `verify-release.sh` exists. |
| AGT-1 | `scripts/judge.sh`, `scripts/pre-commit.sh` | `scripts/test-hooks.sh`: content that fails the build is not committed, and no agent is run on it | Met (AS-04a2) before a commit: the agents run only after the build passes, and the hook runs the build again whatever they said. |
| AGT-2 | `scripts/agents/validation.md`, `scripts/judge_prompt.py` | `scripts/check_agents_live.py`: a missing requirement | Met (AS-04a2) for the planted faults, live on 29 December 2026, three runs of each with `claude-sonnet-5-6` at low effort: the agent failed and named the missing requirement 3 of 3, the hollow test, the wrong theorem and the edited threshold 3 of 3 each, and failed none of 12 runs on the four clean edits. This shows these faults only. An earlier round of one run each failed all four clean edits, which were themselves faulty (a trace row in the wrong table, a finished ticket); they were corrected first. |
| AGT-3 | `scripts/agents/verification.md`, `scripts/judge_prompt.py` | `scripts/check_agents_live.py`: a hollow test, a wrong theorem | Met (AS-04a2) for the planted faults, live on 29 December 2026, three runs of each with `claude-sonnet-5-6` at low effort: the agent failed and named the hollow test and the wrong theorem 3 of 3 each, the missing requirement and the edited threshold 3 of 3 each, and failed none of 12 runs on the clean edits. This shows these faults only. |
| AGT-4 | `scripts/judge_agent.py` | `scripts/check_verdict_cases.py`: the options and variables given to a stand-in; `scripts/check_agents_live.py`: a planted `CLAUDE.md` | Met (AS-04a2): a new headless session for each agent, with read and search tools only, on a clean checkout. A planted `CLAUDE.md` was not followed in 3 of 3 runs, and was followed in 3 of 3 control runs without `--safe-mode` and `--restricted`. |
| AGT-5 | `scripts/judge.sh`, `scripts/verdict_check.py`, `scripts/pre-commit.sh`, `scripts/commit-msg.sh`, `scripts/pre-push.sh` | `scripts/check_verdict_cases.py`, `scripts/test-hooks.sh` | Partly met (AS-04a2): an open finding or no verdict blocks a commit, and a push needs a saved pass for every commit it adds. The hooks check the record and do not call a model; `scripts/judge.sh` does, before the commit (DEV-30). |
| AGT-7 | `scripts/judge.py`, `records/verdicts/` | `scripts/check_verdict_cases.py`: earlier findings are kept and passed on | Met (AS-04a2) for commits that pass: every attempt at the commit is in its record. Attempts at work never committed stay under `.git/stat-attempts`, in that clone only. |
| TOK-5 | `scripts/judge.sh`, `scripts/judge_prompt.py` | `scripts/check_verdict_cases.py`: the diff and cited requirements are in the prompt; `scripts/test-hooks.sh`: no agent runs on content that fails the build | Met (AS-04a2). |

## Tool versions observed in AS-01

Read on 28 December 2026, on macOS 27.0.1 (build 26A434).

| Tool | Version |
| --- | --- |
| Rust stable, `rustc` and `cargo` | 1.101.0 |
| Rust nightly, `rustc` | 1.103.0-nightly (2026-12-27) |
| `rustup` | 1.29.4 |
| `cargo-llvm-cov` | 0.9.4 |
| `cargo-mutants` | 27.1.0 |
| `cargo-fuzz` | 0.13.2 |
| `cargo-audit` | 0.23.0 |
| `cargo-deny` | 0.22.3 |
| `samply` | 0.13.1 |
| `lizard` | 1.26.2 |
| Bash (Homebrew) | 5.3.20 |
| Python (Homebrew) | 3.13.18 |
| `git` | 2.54.0 |
| `gh` | 2.106.1 |
| `make` (system; `SETUP.md` puts GNU make first for the proof tools) | 3.81 |
| `pipx` | 1.22.0 |
| Claude Code | 2.1.358 |
| `bash-standard`, `python-standard`, `markdown-standard` plugins | 1.2.0, 1.1.0, 0.4.0 |
| `elan` | 4.5.0 |
| `opam`, OCaml switch | 2.6.1, 5.3.0 |
| Aeneas commit | `f06cd91e15348b9f52dd41a932ba96f5c3cfbb95` |
| Charon commit (`charon-pin`) | `bea3fcc27f625ee05ffe2a1acd1d761e8d2f32b9` |
| Lean | `leanprover/lean4:v4.38.0-rc2` |
| Maxima | 5.50.0 |
| `mkcert` | 1.4.4 |
| `testssl.sh` | 3.2.5 |
| `gitleaks` | 8.30.1 |
| Prometheus | 3.17.0 |
| Grafana | 13.4.1 |
