# Handover

Short state for the next ticket (TOK-1).

## After AS-03

- The workspace has `crates/stats-core` (no dependencies) and `crates/stats-server` (library and thin binary). Neither has behaviour yet. The only test runs the server binary.
- Lints are in the root `Cargo.toml`; test exemptions are in `clippy.toml`. A new crate needs `[lints] workspace = true`. The build also forbids `unsafe`, `unwrap`, `expect` and `panic!` outside tests on the command line, so no `allow` attribute can switch them off. A third-party macro that emits its own `allow` for one of them (`tokio::main` may) would clash with this.
- Rust is pinned to 1.101.0. Tool versions are in `config/tools.yaml`.

## Commands

One command checks everything that exists so far, and stops at the first failure:

```bash
bash scripts/build.sh
```

Its steps are the set-up check, standards, secrets, dependencies, complexity, format, lint, build, test, coverage, mutants and docs, each a script or command named in `scripts/build.sh`. Lines starting `note` say what a check had nothing to look at. Full logs are in `target/build-logs`. It needs the network to fetch the advisory database.

It tests every mutant, as a push must. For a commit, test only the changed code:

```bash
bash scripts/build.sh --mutants-since HEAD
```

For AS-04:

- The hooks call the two commands above.
- The scheduled audit (DEP-4) is `scripts/check-dependencies.sh --audit-only`.
- GitHub Actions needs the full history for the secret scan, and the nightly named in `scripts/check-coverage.sh`.

To show that the build still stops on each planted breach (several minutes):

```bash
bash scripts/test-checks.sh
```

It is not a step of the build, because it runs the build itself. The gate scenarios are in `scripts/breaches.sh`.

## Watch for

- Code must be fully covered and have no surviving mutant, including the server shell.
- Tool versions are compared exactly. An update to any tool, including Claude Code's own automatic update, stops the build until Jon approves and the new version is recorded.
- A Homebrew Rust is installed too. The build uses the pinned `rustup` toolchain whatever `PATH` says; a `cargo` command typed by hand may not.
- BLD-1, SET-3 and DEP-7 are only partly met; see `TRACE.md`.
- DEV-1 in `DEVIATIONS.md` is decided. DEV-2 to DEV-7 await Jon.
- `deny.toml` allows MIT and Apache-2.0 only; a later dependency under another licence needs a stated reason. The licence files (OSS-1) and `CITATION.cff` (OSS-6) do not exist yet.
