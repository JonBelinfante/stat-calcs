# Trace

Each requirement, the design element that meets it, its test or proof, and the latest result. A result says only what was observed (ART-11). Rows are added ticket by ticket.

There is no `DESIGN.md` yet, so the design element is the file that meets the requirement.

## Requirements

| ID | Design element | Test or proof | Latest result |
| --- | --- | --- | --- |
| BLD-1 | Git remote on GitHub; Cargo workspace; `scripts/build.sh` | `scripts/build.sh` | Partly met (AS-02): one command checks the set-up and the standards, then formats, lints, builds, tests and documents. There is nothing to prove or validate yet. |
| DEP-3 | `Cargo.lock`, `rust-toolchain.toml` (1.101.0) | `cargo build --locked` | Met (AS-01) |
| PRJ-1 | Root `Cargo.toml`, `crates/stats-core`, `crates/stats-server` | `cargo build --locked`; inspection of the manifests | Met for versions and lints (AS-01). There are no dependencies to declare yet. |
| PRJ-2 | `src/lib.rs` in each crate; thin `src/main.rs` in `stats-server` | Inspection | Met (AS-01): the crates hold no logic yet. |
| PRJ-3 | Crate layout | None: there are no tests, benchmarks or examples yet | Not yet exercised |
| PRJ-4 | Crate documentation; `missing_docs` denied | `cargo doc --locked --no-deps` with `-D warnings` | Met (AS-01) for the crate documentation. There are no public items or examples yet. |
| PRJ-5 | `rustfmt.toml`, `clippy.toml`, `rust-toolchain.toml`; edition 2024 | `cargo fmt --check`, `cargo clippy` | Files and edition met (AS-01). There is no public API to hold to the API Guidelines yet. |
| SET-1 | `SETUP.md`, `START.md` | Signed tag `setup-complete` | Met: the tag verifies and its report ends `RESULT PASS` (checked in AS-01). The report was not rerun. |
| SET-2 | `SETUP.md` | Review during AS-01 | No correction needed by anything seen in AS-01. The steps were not rerun, and the file says it has not been run on a clean Mac. |
| SET-3 | `scripts/verify-setup.sh`, `scripts/runtime.sh`, `NOTICE` | Signed tag `setup-complete` | Partly met: the script passed and Jon signed. `NOTICE` names `runtime.sh` as third-party and says Claude wrote `verify-setup.sh` (DEV-1). The locked record does not exist until AS-04a. |
| QUA-2 | Root `Cargo.toml` lints; `format` and `lint` steps of `scripts/build.sh` | `scripts/build.sh` | Met (AS-02): both steps pass, with `clippy::pedantic` denied. |
| QUA-3 | `unsafe_code = "forbid"` and the Clippy lints in `Cargo.toml`; the same four forbidden again in the `lint` step of `scripts/build.sh`; `clippy.toml` | `scripts/test-checks.sh` plants `unsafe`, `unwrap`, `expect`, `panic!`, an `allow` attribute and a crate without the workspace lints | Met (AS-02): each stopped the build, and `unwrap`, `expect` and `panic!` in a test module passed. |
| DEP-5 | `scripts/check-tools.sh` | `scripts/test-checks.sh`: plugin missing, disabled and wrong version | Met (AS-02). |
| DEP-6 | `scripts/check-tools.sh` | As DEP-5, and an altered checker file | Met (AS-02): each stopped the build with a message. |
| DEP-7 | `scripts/check-standards.sh` | `scripts/test-checks.sh` plants a bad file of each language | Partly met (AS-02): it blocks in the build command. No commit hook (AS-04) or full gate runs it yet (DEV-5). |
| DEP-8 | `SETUP.md` step 4 | `scripts/check-tools.sh` compares the built and installed checker files with the published checksums | Met (AS-02) as far as the files show: the checksums match. How the clone was made was not observed. |
| DEP-9 | `config/tools.yaml`, `scripts/check-tools.sh` | `scripts/test-checks.sh`: tool missing, wrong version, entry removed | Met (AS-02) for the listed tools. The secret scanner is not yet named in `DESIGN.md` (DEV-3). |
| BLD-5 | `config/tools.yaml`, `rust-toolchain.toml` | `scripts/check-tools.sh` | Versions recorded and checked (AS-02). The ticket that closes it is AS-09. |
| SCR-6 | Version guard in each script; `bash` in `config/tools.yaml` | `scripts/check-tools.sh` | Met (AS-02) with Bash 5.3.20. |
| TOK-4 | `scripts/build.sh` | Output seen in `scripts/test-checks.sh` | Met for the build (AS-02): a line for each step, or the first failure lines, with full logs in `target/build-logs`. |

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
