# Handover

Short state for the next ticket (TOK-1).

## After AS-04

- The workspace has `crates/stats-core` (no dependencies) and `crates/stats-server` (library and thin binary). Neither has behaviour yet. The only test runs the server binary.
- Lints are in the root `Cargo.toml`; test exemptions are in `clippy.toml`. A new crate needs `[lints] workspace = true`. The build also forbids `unsafe`, `unwrap`, `expect` and `panic!` outside tests on the command line, so no `allow` attribute can switch them off. A third-party macro that emits its own `allow` for one of them (`tokio::main` may) would clash with this.
- Rust is pinned to 1.101.0. Tool versions are in `config/tools.yaml`.
- AS-04 is Blocked until Jon protects `main`. See below.
- The review checklist is `docs/REVIEW-CHECKLIST.md` (REV-7).

## Hooks and the command guard

- Run `bash scripts/install-hooks.sh` once in a clone. It writes two small hooks under `.git/stat-hooks` and sets `core.hooksPath` to that folder. They run `scripts/pre-commit.sh` and `scripts/pre-push.sh`.
- Both check out the commit itself into a temporary folder and run `scripts/build.sh` there, so unstaged and untracked files are not counted. A commit tests the changed mutants; a push tests them all, on the newest commit of each ref.
- The push hook refuses `main`, tags, deletions and anything but a fast-forward. The commit hook refuses commits on `main`.
- A push keeps its connection open while the full build runs. A slow build could make GitHub close it.
- AS-04a adds the two agents where `scripts/hook.sh` says so, after the build passes.
- `.claude/settings.json` denies some commands, and runs `scripts/guard_command.py` before each one. It matches words: it is a barrier, not proof (BLD-7). A script file, another program or an edit of the settings could get past it.

## What Jon must do

Wait until the `Checks` workflow has run once on `build`, or GitHub will not offer its job to choose. Then, in the repository on GitHub, open Settings, Branches, and add a classic branch protection rule for `main`:

1. Turn on "Require a pull request before merging". Turn **off** "Require approvals": the builder uses your account, so you could not approve its pull request, and could never merge it.
2. Turn on "Require status checks to pass before merging" and "Require branches to be up to date before merging". Add the check `build-and-test`, with GitHub Actions as its source.
3. Turn on "Do not allow bypassing the above settings".
4. Leave "Allow force pushes" and "Allow deletions" off.
5. Save, and tell the builder. It can read the rule, but not change it.

Do not require `claude-review` or a local gate status yet. The tickets for the final review (AGT-8) and the gate (LOC-6) add them.

After this you cannot push to `main` yourself either: every change goes through a pull request. Until this branch is merged, `main` has no `Checks` workflow, so a pull request from a branch made from `main` would wait for a check that never runs.

The Git hooks also apply to you in this clone. To sign and push a tag, or to commit while on `main`, use `git push --no-verify origin <tag>` or `git commit --no-verify` in your own terminal. The command guard affects only Claude Code.

## GitHub Actions

- `.github/workflows/checks.yml` runs `scripts/build.sh` on a `macos-26` runner for pushes to `build` and pull requests to `main`. The job is `build-and-test`.
- The runner cannot repeat the whole set-up check (DEV-8). Lines starting `note  hosted:` say what was left out.
- `.github/workflows/audit.yml` audits dependencies daily. GitHub runs a schedule only from the default branch, so it starts after the merge.

## Commands

One command checks everything that exists so far, and stops at the first failure:

```bash
bash scripts/build.sh
```

Its steps are the set-up check, standards, secrets, guard, hooks, dependencies, complexity, format, lint, build, test, coverage, mutants and docs, each a script or command named in `scripts/build.sh`. Lines starting `note` say what a check had nothing to look at. Full logs are in `target/build-logs`. It needs the network to fetch the advisory database.

It tests every mutant, as a push must. For a commit, test only the changed code:

```bash
bash scripts/build.sh --mutants-since HEAD
```

The build includes `scripts/check_guard.py` and `scripts/test-hooks.sh`, which show that the guard and the hooks block what they should.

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
- DEV-1 in `DEVIATIONS.md` is decided. DEV-2 to DEV-8 await Jon.
- `deny.toml` allows MIT and Apache-2.0 only; a later dependency under another licence needs a stated reason. The licence files (OSS-1) and `CITATION.cff` (OSS-6) do not exist yet.
