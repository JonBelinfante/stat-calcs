# Deviations

Every departure from the specification or the plan, with its reason and Jon's decision (PRC-9). A missing, wrong or unclear requirement is logged here too (OWN-1).

| ID | Ticket | Departure | Reason | Jon's decision |
| --- | --- | --- | --- | --- |
| DEV-1 | AS-01 | SET-3 says that `scripts/verify-setup.sh` and `scripts/runtime.sh` were taken from the standards checker repository. Only `runtime.sh` comes from it, as SETUP.md step 2 says. This came from a reading of SET-3's wording: its "taken from" clause describes `runtime.sh`. | `NOTICE` lists only `runtime.sh` as third-party material and states that Claude wrote `verify-setup.sh` for this project. SET-3 still has both as check files. | 28 December 2026: `verify-setup.sh` was written by Claude; no change to `SPEC.md`. |
| DEV-2 | AS-01 | AS-01 is marked Done with BLD-1 and SET-3 only partly met, although both are in its acceptance criteria. | BLD-1 needs the single command (AS-02 onwards) and SET-3 needs the locked record (AS-04a), so neither can be met within AS-01. Both stay open in `TRACE.md`. | Pending |
| DEV-3 | AS-02 | DEP-9 wants the secret scanner named in `DESIGN.md`, which does not exist yet. `config/tools.yaml` records `gitleaks`, and the set-up check confirms it. | The set-up installs `gitleaks`. It must be named in `DESIGN.md` when that file is written. | Pending |
| DEV-4 | AS-02 | `scripts/verify-setup.sh` has 306 lines; REV-5 limits a file to 300. | It is Jon's signed set-up script and the builder does not edit it. | Pending |
| DEV-5 | AS-02 | DEP-7 is in the acceptance criteria of AS-02, but the checkers do not yet run before each commit or in the full gate (LOC-4). | AS-02 runs them in `scripts/build.sh`. The commit hooks come with AS-04, and the full gate later. DEP-7 stays partly met in `TRACE.md`. | Pending |
