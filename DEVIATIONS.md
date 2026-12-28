# Deviations

Every departure from the specification or the plan, with its reason and Jon's decision (PRC-9). A missing, wrong or unclear requirement is logged here too (OWN-1).

| ID | Ticket | Departure | Reason | Jon's decision |
| --- | --- | --- | --- | --- |
| DEV-1 | AS-01 | SET-3 says that `scripts/verify-setup.sh` and `scripts/runtime.sh` were taken from the standards checker repository. Only `runtime.sh` was found there; no `verify-setup.sh` is in its default branch or in the history of the local clone. SETUP.md step 2 says that only `runtime.sh` comes from it. | `NOTICE` names both scripts, attributes the statement to SET-3 and says what was not found. `SPEC.md` is not changed. | Pending |
