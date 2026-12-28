# Product Constitution

Version 1, 27 December 2026. Owner: Jon Belinfante.

These articles bind every person and agent who specifies, builds, checks, releases or operates the product. They take precedence over `SPEC.md`, the design, tickets and any instruction. Work that cannot meet an article is not done.

## Articles

| ID | Article |
| --- | --- |
| ART-1 | **Correct or nothing.** A result is exact to its stated places. The product refuses a request before it approximates an answer. |
| ART-2 | **Exact arithmetic.** No floating point is used in calculation or output. |
| ART-3 | **One definition.** Each value has one written definition, and the product, its documents and its checks all follow it. |
| ART-4 | **Proven calculation.** Every calculation is proven. No proof is assumed, and tests never stand in for a missing one. |
| ART-5 | **Independent evidence.** The builder is never the only judge of whether its results are right. |
| ART-6 | **No weakened checks.** No requirement, test, proof or guardrail is weakened, skipped or altered to obtain a pass. |
| ART-7 | **The caller's data.** Submitted arrays are not stored, logged or shown to another caller. |
| ART-8 | **Secrets stay secret.** Keys and private keys never appear in the repository, logs, metrics or errors. |
| ART-9 | **Fail safely and say so.** Under error or overload the product refuses clearly. It never returns a partial or wrong result. |
| ART-10 | **Repeatable.** The same inputs to the same version give the same results, and a released build can be built again. |
| ART-11 | **Honest claims.** Documents and reports claim only what the evidence shows, and say what it does not. |
| ART-12 | **A person is accountable.** The owner, Jon Belinfante, directs the work and is accountable for it, whichever agents carry it out. Only he approves the specification, accepts the product, merges it or changes this constitution. |

## Changing this constitution

An article is never waived. Only the owner may change the constitution, as a new numbered version with the reason recorded, and never during a build to let that build pass.

## How it is enforced

The file is in the locked record. `TRACE.md` shows the evidence for each article, and `verify-release.sh` fails if any article has none.
