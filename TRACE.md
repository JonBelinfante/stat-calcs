# Trace

Each requirement, the design element that meets it, its test or proof, and the latest result. A result says only what was observed (ART-11). Rows are added ticket by ticket.

There is no `DESIGN.md` yet, so the design element is the file that meets the requirement.

## Requirements

| ID | Design element | Test or proof | Latest result |
| --- | --- | --- | --- |
| BLD-1 | Git remote on GitHub; Cargo workspace | Separate `cargo` commands run by hand | Partly met: there is no single command yet, and no proofs. AS-02 adds the command. |
| DEP-3 | `Cargo.lock`, `rust-toolchain.toml` (1.101.0) | `cargo build --locked` | Met (AS-01) |
| PRJ-1 | Root `Cargo.toml`, `crates/stats-core`, `crates/stats-server` | `cargo build --locked`; inspection of the manifests | Met for versions and lints (AS-01). There are no dependencies to declare yet. |
| PRJ-2 | `src/lib.rs` in each crate; thin `src/main.rs` in `stats-server` | Inspection | Met (AS-01): the crates hold no logic yet. |
| PRJ-3 | Crate layout | None: there are no tests, benchmarks or examples yet | Not yet exercised |
| PRJ-4 | Crate documentation; `missing_docs` denied | `cargo doc --locked --no-deps` with `-D warnings` | Met (AS-01) for the crate documentation. There are no public items or examples yet. |
| PRJ-5 | `rustfmt.toml`, `clippy.toml`, `rust-toolchain.toml`; edition 2024 | `cargo fmt --check`, `cargo clippy` | Files and edition met (AS-01). There is no public API to hold to the API Guidelines yet. |
| SET-1 | `SETUP.md`, `START.md` | Signed tag `setup-complete` | Met: the tag verifies and its report ends `RESULT PASS` (checked in AS-01). The report was not rerun. |
| SET-2 | `SETUP.md` | Review during AS-01 | No correction needed by anything seen in AS-01. The steps were not rerun, and the file says it has not been run on a clean Mac. |
| SET-3 | `scripts/verify-setup.sh`, `scripts/runtime.sh`, `NOTICE` | Signed tag `setup-complete` | Partly met: the script passed and Jon signed, and `NOTICE` names both scripts. The locked record does not exist until AS-04a. See DEV-1 in `DEVIATIONS.md` on the scripts' origin. |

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
