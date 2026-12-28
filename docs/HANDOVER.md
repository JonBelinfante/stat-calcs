# Handover

Short state for the next ticket (TOK-1).

## After AS-02

- The workspace has `crates/stats-core` (no dependencies) and `crates/stats-server` (library and thin binary). Neither has behaviour or tests yet.
- Lints are in the root `Cargo.toml`; test exemptions are in `clippy.toml`. A new crate needs `[lints] workspace = true`. The build also forbids `unsafe`, `unwrap`, `expect` and `panic!` outside tests on the command line, so no `allow` attribute can switch them off. A third-party macro that emits its own `allow` for one of them (`tokio::main` may) would clash with this.
- Rust is pinned to 1.101.0. Tool versions are in `config/tools.yaml`.

## Commands

One command checks everything that exists so far, and stops at the first failure:

```bash
bash scripts/build.sh
```

Its steps are the set-up check (`scripts/check-tools.sh`), the standards checks (`scripts/check-standards.sh`), format, lint, build, test and docs. Full logs are in `target/build-logs`. Add later checks as steps in `scripts/build.sh`.

To show that the build still stops on each planted breach (about a minute):

```bash
bash scripts/test-checks.sh
```

It is not a step of the build, because it runs the build itself.

## Watch for

- Tool versions are compared exactly. An update to any tool, including Claude Code's own automatic update, stops the build until Jon approves and the new version is recorded.
- A Homebrew Rust is installed too. The build uses the pinned `rustup` toolchain whatever `PATH` says; a `cargo` command typed by hand may not.
- BLD-1, SET-3 and DEP-7 are only partly met; see `TRACE.md`.
- DEV-1 in `DEVIATIONS.md` is decided. DEV-2 to DEV-5 await Jon.
- `deny.toml` comes with AS-03. The licence files (OSS-1) and `CITATION.cff` (OSS-6) do not exist yet.
