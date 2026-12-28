# Review checklist

The checks a reviewer makes on each commit and on the whole pull request (REV-7). The validation agent, the verification agent and the final review use it (AGT-2, AGT-3, AGT-8). Scripts decide whatever can be measured, and no reviewer overrules a failed script (AGT-1).

Report each finding with its file, line and requirement or article ID. Do not edit the work (AGT-4). An open finding blocks (AGT-5).

## Constitution

- ART-1, ART-2: results are exact or refused, and no floating point is used in calculation or output.
- ART-3: each value has one written definition, which code, documents and checks follow.
- ART-4: every calculation is proven, and no test stands in for a proof.
- ART-5: expected results come from the independent model or another outside source, not from the builder.
- ART-6: no requirement, test, proof or guardrail is weakened or skipped to obtain a pass.
- ART-7, ART-8: no submitted array, key or secret reaches a log, a metric, an error or the repository.
- ART-9: errors and overload refuse clearly, with no partial result.
- ART-10: the same inputs and version give the same results, and pins are unchanged or approved.
- ART-11: documents claim only what the evidence shows, and say what it does not.
- ART-12: nothing approves, merges or changes what only the owner may.

## The commit

- One ticket, at most 400 changed lines of hand-written Rust, on the single feature branch (REV-1).
- Code, tests, proofs and documents are together, and something can be checked (REV-2).
- The message says what, why, which requirement IDs and how it was verified (REV-3).
- Every requirement the commit claims is met, and nothing its ticket requires is missing (AGT-2).
- History is only added to (TRK-6).

## Code

- Names are clear, public items are documented and comments say why (REV-5).
- One purpose for each module; functions of at most 50 lines and files of at most 300; no dead or commented-out code (REV-5).
- No `unsafe`, `unwrap`, `expect` or `panic!` outside tests (QUA-3).
- No `todo!`, `unimplemented!`, `TODO` or `FIXME` is left (GRD-4).
- New dependencies are allowed ones, pinned and licensed as `deny.toml` permits (DEP-1, DEP-2, DEP-3, OSS-2).

## Tests and proofs

- Each test would fail if the behaviour were wrong (AGT-3).
- No test is ignored or disabled, and each coverage or mutation exclusion has a reason that holds (GRD-5, MUT-2).
- Each theorem states its requirement, has a plain English statement beside it, and uses no `sorry`, added axiom or unexplained exclusion (AGT-3, REV-6, GRD-6).

## Checks and records

- A change to a check script, hook, threshold or agent instruction has Jon's approval once the record is locked (AGT-6).
- `TRACE.md` has a row for each requirement touched, with only what was observed (GRD-3, ART-11).
- Each departure is in `DEVIATIONS.md`, and each change of ticket state is in `docs/TICKET-LOG.md` (PRC-9).
