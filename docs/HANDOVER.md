# Handover

Short state for the next ticket (TOK-1).

## After AS-09

- The workspace has `crates/stats-core` (no dependencies) and `crates/stats-server` (library and thin binary). The core has one proven function, `rounding::divide_half_even` (ACC-2); the server has no behaviour yet.
- Lints are in the root `Cargo.toml`; test exemptions are in `clippy.toml`. A new crate needs `[lints] workspace = true`. The build also forbids `unsafe`, `unwrap`, `expect` and `panic!` outside tests on the command line, so no `allow` attribute can switch them off. A third-party macro that emits its own `allow` for one of them (`tokio::main` may) would clash with this.
- Rust is pinned to 1.101.0. Tool versions are in `config/tools.yaml`.
- AS-04 is Done: Jon protected `main` on 29 December 2026. The rule is described below.
- The review checklist is `docs/REVIEW-CHECKLIST.md` (REV-7).

## After AS-10

- The verdict is GO. `DESIGN.md` has the evidence, the STY-2 findings, the traps and what is unproven; read it before writing core code.
- The core has `wide::Wide` (320 bits, `checked_mul`, `at_most`) and `roots::{floor_root, rounded_root}`, all proven. AS-14 adds only what a calculator needs.
- No `for i in 0..n`, no iterator adapters, no `?`, and no standard sort in the core: Aeneas cannot take them.
- AS-19 and the order-based calculators need their own proven sort. AS-10a has since proven one.

## After AS-10a

- The verdict is GO. The core has `sorting::sorted`, proven in `proofs/StatsCore/Sorting.lean`. AS-19 builds on it.
- Two sorts of 100,000 random values take about 12 ms on one thread and 17 ms with 8 threads, of an estimated 30 ms for a request. Measure whole requests before relying on VOL-03; `DESIGN.md` has the faster choices.
- `for x in &mut slice` gives an axiom in the translation; use `iter_mut()`.
- The route for the bands of AS-25 is in `DESIGN.md`, unproven.

## After AS-10b

- `scripts/verify-setup.sh` now imports `scripts/setup-checks.sh`; both are check files (SET-3). Jon ran `SETUP.md` step 8 on the split script on 29 December 2026 and it passed (DEV-4, closed). Agents never run it.
- `SETUP.md` step 2 does not name the new file (DEV-15).

## After AS-11

- `QUERY` works through `axum`, but only with `any` and a method test. `DESIGN.md` lists what AS-17 needs, including lost early refusals and the default body limit.
- AS-17 adds BSD-3-Clause and Unicode-3.0 to `deny.toml` with the crates that need them (DEV-16, agreed).

## After AS-11b

- The weather data for 2024 and 2025 has no gaps and one decimal place. `DESIGN.md` has the request URLs and findings.
- AS-11b is Done. Weather data is CC BY-SA 4.0 for London and CC BY 4.0 for Heathrow (WX-8), and the free Open-Meteo service is used because the project is non-commercial (DEV-19).
- AS-40b must leave out model-filled Heathrow hours (DEV-21).

## After AS-04a1

- AS-04a was split into tickets (DEV-23, then DEV-29). AS-04b waits for all of them.
- `scripts/check_process.py` judges PRC-1 to PRC-9 as PASS, FAIL or NOT CHECKABLE YET. The build runs only its planted breaches; both hooks run it on the real history after the build. `--mode release` passes only if all nine pass, and is for `verify-release.sh`.
- A finding stops a commit unless a row of `DEVIATIONS.md` quotes its key in backticks. Once AS-04a is Done, the row must say that Jon accepted it (DEV-28).
- A ticket that section 16 does not name goes in `config/tickets.json` with its DEV row. That file and the `process_*.py` scripts are check files, to be locked by AS-04a5.
- AS-40a: the model's commit message needs the line `Model inputs: main, testdata/weather`, and comparisons go under `results/validation/` (PRC-7).
- PRC-1 takes a document as written by its stage only when that stage's ticket commits it, and code as a calculator when a ticket from increment 1 on changes Rust.
- PRC-8 needs GitHub's repository activity as JSON (`--activity`) to rule out a force push: `gh api 'repos/JonBelinfante/stat-calcs/activity?per_page=100'`. More than 100 entries need paging.
- AS-04a1's Done time must be earlier than AS-04a2's In progress time, or PRC-3 fails.

## After AS-04a2

- AS-04a2 is the agents. Still to do: AS-04a3 (the BLD-6 run over earlier commits and the fixes), AS-04a4 (GRD-3 to GRD-8, GRD-13, GRD-14), AS-04a5 (the locked record, GRD-1, GRD-2, AGT-6, DEP-10). The commit of AS-04a3 adds the Done row of AS-04a2.
- To commit: stage the work, write the message to a file, run `bash scripts/judge.sh --message FILE`, then `git commit -F FILE`. The judge builds the staged tree, runs both agents and stages `records/verdicts/<digest>.json`. Any change to the content, parents or message needs a new run. A fail is not run again on the same content; no verdict (timeout, budget, error, malformed answer) may be.
- Run `bash scripts/install-hooks.sh` again in an older clone: it adds `commit-msg`, and `pre-commit` refuses to run without it.
- The judge needs the Claude login in the user's home folder. It runs `~/.local/bin/claude` with a cap of 2.00 USD and 900 seconds for each agent (`scripts/judge_agent.py`).
- Attempts are kept in `.git/stat-attempts`, by parent commit. A record is evidence, not proof: until AS-04a5 locks the record, the builder can change the scripts, and could write a record by hand.
- The digest covers the tree without `records/verdicts`, and the parents. A merge commit made on GitHub has no record, so PRC-5 will fail on it once AS-04a is Done: settle that before the first merge.
- AS-04a3: records for earlier commits cannot be added as things stand. `pre-commit` refuses any other file in `records/verdicts`, and `scripts/judge.py` judges only what is staged.
- AS-04a3: a trial agent found, on commit 5db1cd9, that release mode ignores a ticket left Blocked, and that nothing plants a breach of PRC-2's go or no-go clause or of PRC-4's empty reason.
- A push needs a saved passing verdict for every commit it adds (DEV-30). A commit made without the hooks, such as by cherry-pick or a merge made on GitHub and merged back, has none and is refused.
- The commit of AS-04a2 carries a change to `SPEC.md` that Jon applied himself (ART-12) and signs after the commit: the push rule of AGT-5, and a drafted sentence that an accepted failure about a past commit counts as passed. That sentence is not built: `check_process.py --mode release` still reports FAIL (DEV-31).
- A fail is bound to the content, not the message. A finding about the message alone still needs a change to the content before the judge runs again.
- `python3.13 scripts/check_agents_live.py --out FOLDER` plants faults and calls the models. It is not part of the build. Run it after changing a prompt, the schema or the options.

## Proofs

- `scripts/check-proofs.sh` translates the core, compares it with `proofs/StatsCore/Translated.lean`, builds the proofs and audits them. `DESIGN.md` says how and why.
- After any change to the core's source, even a comment, run `bash scripts/check-proofs.sh --update`, then fix the proofs and commit both.
- Each file under `proofs/StatsCore` is built and audited, imported or not. A Lean warning is an error; Lake's warning about importing a Mathlib module is not. Give each theorem a plain English statement above it (REV-6), and name its requirement.
- `bash scripts/check-proofs.sh` alone takes about 50 seconds once `target/proof-cache` exists; without it, it took about 3 minutes before AS-10 and has not been timed since. `cargo clean` deletes the cache; it is 2.5 GB, and the disk is nearly full (about 11 GB free on 28 December).
- `target/proofs/project` may name a cache elsewhere, left by a run with `PROOF_CACHE` set. Check `packagesDir` in its `lakefile.toml` before building there, or Lake compiles Mathlib from source.
- To try a proof quickly, edit the copy in `target/proofs/project` and run `ELAN_TOOLCHAIN="$(< lean-toolchain)" CI=true lake build` there, then copy it back. The next check deletes that folder.
- Never run `lake` or `elan` from another folder without naming the toolchain: elan downloads its default.
- `step*` handles branches and `omega` the arithmetic. `Rounding.lean` and `Wide.lean` are worked examples; `Roots.lean` shows a loop.
- If `step` fails on a `match` of a constant inside a `do` block, run `simp` first.

## Hooks and the command guard

- Run `bash scripts/install-hooks.sh` once in a clone. It writes three small hooks under `.git/stat-hooks` and sets `core.hooksPath` to that folder. They run `scripts/pre-commit.sh`, `scripts/commit-msg.sh` and `scripts/pre-push.sh`.
- Both check out the commit itself into a temporary folder and run `scripts/build.sh` there, so unstaged and untracked files are not counted. A commit tests the changed mutants; a push tests them all, on the newest commit of each ref.
- The push hook refuses `main`, tags, deletions and anything but a fast-forward, and a commit with no saved verdict. The commit hook refuses commits on `main`.
- A push keeps its connection open while the full build runs. A slow build could make GitHub close it.
- After the build, both hooks run `scripts/check_process.py`. `pre-commit` then requires the agents' record of what is staged, and `commit-msg` requires the message it judged.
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
- It runs the proofs with the released Aeneas and Charon of the pinned commits (DEV-10). Changing `aeneas-commit` means changing the release tag and checksum in `scripts/install-hosted-tools.sh`. The first run with proofs has not been watched yet.
- `.github/workflows/audit.yml` audits dependencies daily. GitHub runs a schedule only from the default branch, so it starts after the merge.

## Commands

One command checks everything that exists so far, and stops at the first failure:

```bash
bash scripts/build.sh
```

Its steps are the set-up check, standards, secrets, guard, verdicts, hooks, process, dependencies, complexity, format, lint, build, test, coverage, mutants, proofs and docs, each a script or command named in `scripts/build.sh`. Lines starting `note` say what a check had nothing to look at. Full logs are in `target/build-logs`. It needs the network to fetch the advisory database.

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
- `DEVIATIONS.md` marks each entry Pending until Jon decides it.
- The tool check compares the version of git. A terminal that uses Xcode's git fails it; `export DEVELOPER_DIR=/Library/Developer/CommandLineTools` selects the recorded one.
- The newest `spec-approved` tag is the approval in force. `spec-approved-3` signs the text before the changes of 29 December 2026; `spec-approved-4` signs them.
- `deny.toml` allows MIT and Apache-2.0 only; a later dependency under another licence needs a stated reason. The licence files (OSS-1) and `CITATION.cff` (OSS-6) do not exist yet.
