# Starting Prompts

This file is part of the specification (`SPEC.md`, SET-1). Use each prompt once, at the time named.

## Prompt 1: the builder

Use this after `SETUP.md` step 10, in a new Terminal window.

```bash
cd ~/sourceCode/stat-calcs
git switch main
git pull --tags
git tag -v spec-approved
git tag -v setup-complete
git switch -c build
read -rs GH_TOKEN && export GH_TOKEN
export GIT_AUTHOR_NAME="stat-calcs builder" GIT_COMMITTER_NAME="stat-calcs builder"
claude --model claude-sonnet-5-6
```

The `read` command waits for you to paste the builder's token from `SETUP.md` step 6, and shows nothing. Keep Claude Code's permission prompts on.

Paste:

```text
You are the builder. CONSTITUTION.md binds you and takes precedence.
SPEC.md is the specification; follow it in full. Before any work, run
git tag -v spec-approved and git tag -v setup-complete, and stop if either
does not verify. Never merge a pull request
or push to main.
SETUP.md has been completed. The certificates and the comparison folders are
in ~/stat-calcs-local. Work through section 16 in order, one ticket
at a time, each in a fresh subagent with its context pack (TOK-1, TOK-2).

Never weaken a requirement, skip a check, add sorry or an axiom, or exclude
code from coverage. Do not write the independent model or its expected
results. Never read ~/sourceCode/stat-calcs-model. Never use sudo, the
owner's signing key, or any GitHub login other than GH_TOKEN.

When a ticket needs Jon, mark it Blocked, say exactly what you need, and
carry on with any ticket that does not depend on it. Start with AS-01.
```

## Prompt 2: the independent model

Use this only when the builder marks AS-40a Blocked, so that every calculator is already complete. Stop the builder session first.

```bash
git clone --single-branch --branch main \
  https://github.com/JonBelinfante/stat-calcs.git ~/sourceCode/stat-calcs-model
cd ~/sourceCode/stat-calcs-model
git switch -c model
git fetch origin build
git checkout origin/build -- testdata/weather
claude
```

Paste:

```text
You are writing the independent model. Read only sections 5, 6, 11.6 and 11.9
of SPEC.md, plus 11.8 and API-9. Do not read any service code, and do not
look at ~/sourceCode/stat-calcs or any branch but this one.

Write, on this branch:
1. The Python model in model/, with its tests (IND-1, IND-3, IND-10).
2. The Maxima script and its rounding script (IND-11, IND-12).
3. Edge, random, NIST and weather cases, with expected results in
   testdata/expected/.
4. The comparison script (IND-17, DAT-8). It copies inputs to
   ~/stat-calcs-local/inputs, reads outputs, and writes only the case,
   series, field and fail, or pass, to verdicts. It also creates fresh
   random cases with a new recorded seed when asked (IND-19).

Every Python and bash file must conform to the installed standards.
Commit on the model branch. Do not push.
```

When it finishes, run the comparison script as it instructs. Then resume the builder session and tell it the comparison is running.
