# Ticket log

Each change of ticket state. Times are UTC.

| Ticket | From | To | Time | Reason | Notes |
| --- | --- | --- | --- | --- | --- |
| AS-01 | To do | In progress | 2026-12-28T15:47:27.825Z | Work started | |
| AS-01 | In progress | Checking | 2026-12-28T15:50:12.568Z | Checks started | |
| AS-01 | Checking | Done | 2026-12-28T15:51:21.472Z | Checks passed; BLD-1 and SET-3 carried forward (DEV-2) | Commit f386302; 1 attempt; 78874 tokens. Amended once before any push (one word in NOTICE). Checking agents run at AS-04a (BLD-6). |
| AS-02 | To do | In progress | 2026-12-28T15:54:55.346Z | Work started | |
| AS-02 | In progress | Checking | 2026-12-28T16:02:41.042Z | Checks started | |
| AS-02 | Checking | Done | 2026-12-28T16:04:21.483Z | Checks and planted breaches rerun by the orchestrator; DEP-7 and BLD-1 carried forward (DEV-5) | Commit eb82bf2; 1 attempt; 166090 tokens; low effort. |
| AS-03 | To do | In progress | 2026-12-28T16:04:23.020Z | Work started | Time the context pack was written. |
| AS-03 | In progress | Checking | 2026-12-28T16:12:03.627Z | Checks started | |
| AS-03 | Checking | In progress | 2026-12-28T16:27:51.463Z | `test-checks.sh` failed on the committed tree; unpushed commit 8a4c268 amended | A planted scenario needed uncommitted changes to commit. |
| AS-03 | In progress | Checking | 2026-12-28T16:33:27.958Z | Checks started | |
| AS-03 | Checking | Done | 2026-12-28T16:58:30.697Z | Build and planted breaches rerun on the clean tree by the orchestrator; DEP-4, MUT-3 and QUA-4 partly met (DEV-7) | Commit 9dd8b75; 2 attempts; 171990 tokens; low effort. |
| AS-04 | To do | In progress | 2026-12-28T16:58:41.000Z | Work started | Time the context pack was written. |
| AS-04 | In progress | Checking | 2026-12-28T17:15:25.380Z | Checks started | |
| AS-04 | Checking | Blocked | 2026-12-28T17:16:11.050Z | Jon must add branch protection to `main`; the settings are in `docs/HANDOVER.md` | Then confirm the rule, and that the `Checks` job passed on GitHub. A merge by the builder is blocked in the guard's tests; it was not tried on GitHub. |
| AS-09 | To do | In progress | 2026-12-28T18:00:40.000Z | Work started | Time the context pack was written. |
| AS-09 | In progress | Checking | 2026-12-28T18:51:19.668Z | Checks started | |
| AS-09 | Checking | Done | 2026-12-28T19:10:43.815Z | Build and every planted breach passed on the uncommitted tree; hosted run with proofs not yet observed | 1 attempt. The proof step adds about 20 s, or 3 minutes with no cache. |
| AS-09 | Done | Done | 2026-12-28T19:48:54.516Z | Pushed; the hosted run 52369567177 passed, proofs included | Note only, no state change. Commit 8cdac70; 1 attempt; 101941 tokens; high effort. |
| AS-10 | To do | In progress | 2026-12-28T19:48:54.000Z | Work started | Time the context pack was written. |
| AS-10 | In progress | Checking | 2026-12-28T20:13:14.655Z | Checks started | |
| AS-10 | Checking | Done | 2026-12-28T20:15:12.848Z | GO: the build passed with every mutant and proof on the uncommitted tree; hosted run not yet observed | 1 attempt. |
| AS-10 | Done | Done | 2026-12-28T21:22:33.413Z | Pushed; hosted run 52382964432 failed twice because GitHub assigned no macOS runner, so no hosted check ran | Note only, no state change. Commit a7cadb5; 1 attempt; 268222 tokens; high effort. Breach tests passed (44 cases) on the clean tree. |
| AS-10a | To do | In progress | 2026-12-28T21:22:33.430Z | Work started | Time the context pack was written. |
| AS-10a | In progress | Checking | 2026-12-28T22:51:19.168Z | Checks started | |
| AS-10a | Checking | Done | 2026-12-28T22:53:27.352Z | GO: the build passed with every mutant and proof on the uncommitted tree; breach tests and hosted run not yet observed | 1 approach, with many proof builds on one case (see `DESIGN.md`); no escalation. |
| AS-10a | Done | Done | 2026-12-29T00:13:05.000Z | Committed and pushed; hosted run 52413611765, result not observed by this ticket | Note only, no state change. Commit cb31dfa. `test-checks.sh` on the clean committed tree first failed at `dependencies` (advisory database fetch, Mac asleep); the rerun passed all 44 cases. |
| AS-10b | To do | In progress | 2026-12-29T00:02:00.000Z | Work started | Added ticket (DEV-15). Time approximate. |
| AS-10b | In progress | Checking | 2026-12-29T00:13:05.000Z | Checks started | Old and new set-up scripts matched in 86 stand-in cases; breach tests and Jon's own run not yet observed. |
| AS-10b | Checking | Done | 2026-12-29T00:53:11.000Z | Breach tests passed all 44 cases; pushed; hosted run 52419970576, result not observed by this ticket | Note: commit 054b5b5. Jon's own run of `SETUP.md` step 8 is still awaited (DEV-4). Time recorded, not observed. |
| AS-11 | To do | In progress | 2026-12-29T00:49:40.000Z | Work started | Time approximate. |
| AS-11 | In progress | Checking | 2026-12-29T00:53:11.000Z | Checks started | |
| AS-11 | Checking | Done | 2026-12-29T00:53:11.000Z | `QUERY` works through `axum`; recorded in `DESIGN.md`. The licence check fails for that tree (DEV-16) | 1 attempt. Trial code is not committed. |
| AS-11 | Done | Done | 2026-12-29T01:01:00.000Z | Pushed | Note only, no state change. Commit 6489caa. Time recorded, not observed. |
| AS-11b | To do | In progress | 2026-12-29T00:58:00.000Z | Work started | Time approximate. |
| AS-11b | In progress | Checking | 2026-12-29T01:04:00.000Z | Findings recorded | Time approximate. |
| AS-11b | Checking | Blocked | 2026-12-29T01:04:00.000Z | Jon must decide the data licence (DEV-18) and confirm the free API's terms fit (DEV-19); DEV-20 and DEV-21 also await him | The data has no gaps and the Heathrow source is usable. 1 attempt. |
| AS-11b | Blocked | Blocked | 2026-12-29T08:42:52.000Z | Jon signed new wording (`spec-approved-4`), settling DEV-18 and DEV-20; DEV-19 and DEV-21 still await him | Note only, no state change. `spec-approved-3` also verifies but signs the wording before the change, because the commit failed; the newest tag counts. |
| AS-11b | Blocked | In progress | 2026-12-29T08:44:37.000Z | Jon decided DEV-19 (non-commercial) and DEV-21 | |
| AS-11b | In progress | Checking | 2026-12-29T08:44:37.000Z | Findings and decisions recorded | |
| AS-11b | Checking | Done | 2026-12-29T08:44:37.000Z | WX-1 and the WX-7 source are confirmed, with the changes Jon signed (`spec-approved-4`) and DEV-19 and DEV-21 | 1 attempt. |
| AS-04 | Blocked | In progress | 2026-12-29T09:12:11.000Z | Jon added branch protection to `main` | |
| AS-04 | In progress | Checking | 2026-12-29T09:12:11.000Z | Rule read with `gh api`; merge attempted | `gh pr merge` on a pull request number that does not exist was refused by the command guard. |
| AS-04 | Checking | Done | 2026-12-29T09:12:11.000Z | The rule matches `docs/HANDOVER.md`; the `Checks` job passes on GitHub | BLD-2 and REV-7 stay partly met until AS-04a (DEV-22). |
| AS-04 | Done | Done | 2026-12-29T09:23:57.340Z | Pushed | Note only, no state change. Commit 7ae3c7f. GitHub's activity record shows the push at 09:15:37Z. |
| AS-04a1 | To do | In progress | 2026-12-29T09:15:49.000Z | Work started | Time the context pack was written. Added ticket (DEV-23). |
| AS-04a1 | In progress | Checking | 2026-12-29T09:23:57.340Z | Checks started | The planted breaches of `test-checks.sh` run after the commit. |
| AS-04a1 | Checking | In progress | 2026-12-29T09:24:00.577Z | The standards and complexity checks failed on the new scripts | |
| AS-04a1 | In progress | Checking | 2026-12-29T09:25:00.000Z | Checks started again with the commit | Time approximate. |
| AS-04a1 | Checking | In progress | 2026-12-29T09:30:37.000Z | A review found clauses that the checks missed | `test-checks.sh` was stopped before it finished. |
| AS-04a1 | In progress | Checking | 2026-12-29T09:31:45.377Z | Checks started | The fixes are in the tree. |
| AS-04a1 | Checking | Blocked | 2026-12-29T09:33:27.356Z | Auto mode's check refused a command to amend unpushed commit 7b8ccb7; Jon must say how to commit the fixes | The fixes are staged, not committed. |
| AS-04a1 | Blocked | In progress | 2026-12-29T10:41:52.948Z | Jon approved amending the unpushed commit ("approve option A") | |
| AS-04a1 | In progress | Checking | 2026-12-29T10:41:53.953Z | Commit 7b8ccb7 amended with the stricter checks | 1 attempt. |
| AS-04a1 | Checking | Done | 2026-12-29T11:35:00.000Z | All 45 breach-test cases passed on the clean commit; pushed | Commit 5db1cd9. Time recorded afterwards. |
| AS-04a2 | To do | In progress | 2026-12-29T11:43:16.000Z | Work started | Added ticket (DEV-29). |
| AS-04a2 | In progress | Checking | 2026-12-29T12:15:50.000Z | Checks started | The agents' verdicts on this commit are in its record under `records/verdicts`. |
