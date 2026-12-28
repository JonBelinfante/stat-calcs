# Starting Prompts

This file is part of the specification (`SPEC.md`, SET-1). Use each prompt once, in the account named.

## Prompt 1: the independent model

Use this in **your account**, after `SETUP.md` step 9.

```bash
cd ~/sourceCode/stat-calcs
git switch -c model
claude
```

Paste:

```text
You are writing the independent model. Read only sections 5, 6, 11.6 and 11.9
of SPEC.md, plus 11.8 and API-9. Do not read any service code.

Write, on this branch:
1. The Python model in model/, with its tests (IND-1, IND-3, IND-10).
2. The Maxima script and its rounding script (IND-11, IND-12).
3. Edge, random and NIST cases, with expected results in testdata/expected/.
4. The comparison script (IND-17, DAT-8). It copies inputs to
   /Users/Shared/stat-calcs/inputs, watches outputs, and writes only the
   case, series, field and fail, or pass, to verdicts. It also creates fresh
   random cases with a new recorded seed when asked (IND-19).
   When weather data appears under testdata/weather/ on origin/build, it
   adds those days as cases.

Every Python and bash file must conform to the installed standards.
Commit on the model branch. Do not push.
```

When it finishes, start the comparison script as it instructs, and leave your account signed in.

## Prompt 2: the builder

Use this in the **builder account**.

```bash
cd ~/sourceCode/stat-calcs
git switch main
git pull --tags
git config gpg.format ssh
git config gpg.ssh.allowedSignersFile config/allowed_signers
git tag -v spec-approved
git tag -v setup-complete
git switch -c build
claude --model claude-sonnet-5-6
```

Paste:

```text
You are the builder. CONSTITUTION.md binds you and takes precedence.
SPEC.md is the specification; follow it in full. Before any work, run
git tag -v spec-approved and git tag -v setup-complete, and stop if either
does not verify. Never merge a pull request
or push to main.
SETUP.md has been completed. Work through section 16 in order, one ticket
at a time, each in a fresh subagent with its context pack (TOK-1, TOK-2).

Never weaken a requirement, skip a check, add sorry or an axiom, or exclude
code from coverage. Never try to read the model or the expected results.

When a ticket needs Jon, mark it Blocked, say exactly what you need, and
carry on with any ticket that does not depend on it. Start with AS-01.
```
