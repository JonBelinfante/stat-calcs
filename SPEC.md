# Array Statistics Service: Specification

**Status:** Version 1.1, 28 December 2026. Ready to start; no code yet. `CONSTITUTION.md`, `SETUP.md` and `START.md` are part of this specification. The constitution takes precedence over this document.
The business value in section 2.1 is a proposal and has not been tested with users.

## Contents

- [1. Objective](#1-objective)
  - [Accountability](#accountability)
- [2. Product](#2-product)
  - [2.1 Problem and value](#21-problem-and-value)
  - [2.2 Users](#22-users)
  - [2.3 Outcomes](#23-outcomes)
  - [2.4 Observability expectations](#24-observability-expectations)
  - [2.5 Showcase use case: which days had similar weather?](#25-showcase-use-case-which-days-had-similar-weather)
- [3. Scope](#3-scope)
- [4. Interface](#4-interface)
  - [4.1 Method](#41-method)
  - [4.2 Encoding](#42-encoding)
  - [4.3 Limits](#43-limits)
  - [4.4 API contract](#44-api-contract)
- [5. Results](#5-results)
- [6. Accuracy](#6-accuracy)
- [7. Performance and operation](#7-performance-and-operation)
  - [Size lanes](#size-lanes)
  - [Client retries](#client-retries)
  - [Result cache](#result-cache)
  - [Observability](#observability)
  - [Write-behind logging](#write-behind-logging)
  - [Errors](#errors)
- [8. Dependencies](#8-dependencies)
- [9. Build and release](#9-build-and-release)
  - [Local deployment and pre-merge gate](#local-deployment-and-pre-merge-gate)
  - [Test scripts](#test-scripts)
  - [Before the build](#before-the-build)
- [10. Code standards](#10-code-standards)
  - [10.1 Layers](#101-layers)
  - [10.2 Quality](#102-quality)
  - [10.3 Style](#103-style)
  - [10.4 Calculators](#104-calculators)
  - [10.5 Readability and review](#105-readability-and-review)
  - [10.6 Checking agents](#106-checking-agents)
  - [10.7 Token efficiency](#107-token-efficiency)
  - [10.8 Project layout](#108-project-layout)
- [11. Verification](#11-verification)
  - [11.1 Proof (Lean 4, via Aeneas)](#111-proof-lean-4-via-aeneas)
  - [11.2 Test](#112-test)
  - [11.3 End-to-end scenarios](#113-end-to-end-scenarios)
  - [11.4 Volume tests](#114-volume-tests)
  - [11.5 Security tests](#115-security-tests)
  - [11.6 Independent validation of the calculations](#116-independent-validation-of-the-calculations)
  - [11.7 Mutation testing](#117-mutation-testing)
  - [11.8 Weather comparison](#118-weather-comparison)
  - [11.9 Storing test data and results](#119-storing-test-data-and-results)
- [12. Lifecycle and deliverables](#12-lifecycle-and-deliverables)
  - [Delivery plan](#delivery-plan)
  - [Ticket tracking and workflow](#ticket-tracking-and-workflow)
- [13. Traceability and definition of done](#13-traceability-and-definition-of-done)
  - [Guardrails](#guardrails)
  - [Lifecycle guardrails](#lifecycle-guardrails)
  - [Product acceptance](#product-acceptance)
  - [README](#readme)
  - [One-shot rule](#one-shot-rule)
- [14. Open source release](#14-open-source-release)
- [15. Phase 2: MCP adapter](#15-phase-2-mcp-adapter)
- [16. Delivery breakdown](#16-delivery-breakdown)
  - [16.1 Increment 0: foundations](#161-increment-0-foundations)
  - [16.2 Increment 1: thin end-to-end slice](#162-increment-1-thin-end-to-end-slice)
  - [16.3 Increment 2: remaining values](#163-increment-2-remaining-values)
  - [16.4 Increment 3: security and limits](#164-increment-3-security-and-limits)
  - [16.5 Increment 4: operation](#165-increment-4-operation)
  - [16.6 Increment 5: release](#166-increment-5-release)
  - [16.7 Increment 6: MCP adapter (phase 2)](#167-increment-6-mcp-adapter-phase-2)

## 1. Objective

A production-ready web server, written in Rust, with one read-only endpoint. It takes two numeric arrays of equal length and returns summary statistics for each, plus their correlation. Results are exact to a stated precision, and every calculation is both tested and proven.

### Accountability

The product exists partly to show that a person stays accountable when agents carry out the whole lifecycle.

| Role | Held by | Does | Accountable |
| --- | --- | --- | --- |
| Director of the specification, and owner | Jon | Sets the objective and requirements, decides, approves and accepts | Yes, for the specification and the built solution |
| Spec writer and verifier | Claude | Writes the specification and reviews the evidence | No |
| Builder, model writer and reviewer | Claude agents | Carry out the build, model and review | No |

Accountability is never passed to an agent. Jon discharges it through what is below, and the spec writer prepares it for his decision.

| Area | Jon must be able to show | Evidence |
| --- | --- | --- |
| Specification | It is complete, consistent and testable, within the constitution | Every requirement has a ticket and a check |
| Process | The lifecycle yields the right product built the right way | PRC-1 to PRC-9, ACP-1 to ACP-3 |
| Guardrails | They catch the failures they claim to | GRD-10 planted breaches |
| Tests | They would fail if the behaviour were wrong | Coverage, mutation results, agent verdicts |
| Proofs | The statements proven are the ones that matter | Each theorem traced to a requirement |
| Tooling | The tools exist, are pinned and work | Set-up check, early trials |
| Documentation | A newcomer can build, deploy and use the product | RDM-4 to RDM-6 |
| Result evidence | It supports each claim and states its limits | `TRACE.md`, `REPORT.md` |

- **OWN-1** A failure caused by a missing, wrong or unclear requirement is a specification defect. It is logged in `DEVIATIONS.md` and fixed in the spec, never worked around in code.
- **OWN-2** After the gate passes, a fresh Claude session acting as spec verifier reviews the evidence against each area above and records a verdict and open issues in `REPORT.md`, before Jon accepts.
- **OWN-3** These risks are open at version 1.0 and are closed or recorded as failed during the build:

| Risk | Settled by |
| --- | --- |
| The hardest proofs may not be achievable | AS-09 and AS-10 |
| `SETUP.md` has not been run on a clean Mac | Following it, and SET-2 |
| The weather data has not been downloaded | AS-11b |
| Performance and latency targets are unmeasured | Volume tests |
| The business value is untested with users | Outside this experiment |
| Errors that only an independent source would find show late, after the build | AS-40a |

- **OWN-4** `DECISIONS.md` records each decision Jon makes: what was decided, what was set aside and the reason if he gave one. An agent may draft an entry but never decides or approves one. It starts with the decisions below.
- **OWN-5** Jon records three approvals as Git tags signed with a passphrase-protected SSH key that no agent holds: `spec-approved` for what is to be built, `setup-complete` before the build starts, and `accepted` on the merge commit. A change to a locked document needs a new signed approval, tagged `spec-approved-2` and so on, and the latest one counts. The builder does not start without the first two, and the product is not accepted without the last.

Decisions made while writing version 1.0:

| Decision | Set aside |
| --- | --- |
| Arrays are sent with HTTP QUERY | GET |
| Calculation is on rational numbers | Floating point |
| No human code review; one pull request reviewed by Claude | Human review |
| The calculators are checked by an independent Python model | The builder's tests alone |
| One GitHub account, as this is an experiment | A separate builder account |
| A product constitution binds everyone | The specification alone |
| One macOS account, with the independent model written after the build | A second account for the builder |

## 2. Product

### 2.1 Problem and value

Teams that calculate statistics in their own spreadsheets and scripts can get different answers from the same data, through floating-point rounding and differing definitions. This service gives one agreed, exact and documented calculation that any system can call.

Proposed value, to be tested with real users before it is claimed: consistent results, less duplicated code, and evidence an auditor can inspect.

### 2.2 Users

The first user is Jon, testing for similarities between weather patterns. Pearson correlation measures linear similarity between values paired by position, so lagged or non-linear patterns can be missed. The caller must remove pairs with missing readings.

Developers of systems that need the statistics, the people who rely on the numbers, and whoever operates the service.

### 2.3 Outcomes

| ID | Outcome | Measure |
| --- | --- | --- |
| OUT-1 | Answers can be trusted | No difference from the independent model (section 11.6); section 11.1 proofs check |
| OUT-2 | Fast enough to call inline | PERF-2 met |
| OUT-3 | Safe to operate | OPS and OBS requirements demonstrated, including a triggered alert |
| OUT-4 | Easy to adopt | A new caller gets a correct result using only the published documentation |

Business measures after launch: number of calling systems, requests served, error rate, and calculation code retired by callers. Targets are not yet set.

### 2.4 Observability expectations

What the operator must be able to see. `PRODUCT.md` includes these, and section 7 says how they are met.

| ID | Expectation | Met by |
| --- | --- | --- |
| OBX-1 | Know whether the service is up and ready | OPS-3 |
| OBX-2 | See speed: latency, and whether time goes on queueing or calculating | OBS-2, OBS-10 |
| OBX-3 | See demand: throughput, requests in flight and cache use | OBS-3, IDM-8 |
| OBX-4 | See failures: error rate by status, and the cause in the logs | OBS-4, OPS-1 |
| OBX-5 | See the strain on the machine: CPU, memory and connections | OBS-5 |
| OBX-6 | Be told of a problem without watching a screen | OPS-5 |
| OBX-7 | Look back: 14 days of logs, 30 days of metrics, all in UTC | OPS-6, OBS-8 |
| OBX-8 | Never expose keys or submitted data in any of it | OBS-6, KEY-2, OPS-1 |

### 2.5 Showcase use case: which days had similar weather?

`PRODUCT.md` includes this use case. Sections 11.8 and 11.9 hold its detailed rules.

| | |
| --- | --- |
| User | Jon, or anyone trying the service for the first time |
| Question | Which dates in 2024 and 2025 had similar temperature patterns in London N2? |
| Before | The service is running, and the user has an API key and the saved weather data |
| Trigger | One command runs the whole comparison |

Main flow:

1. The script checks the data against its checksums.
2. For each of the 365 dates it sends that day's 24 hourly temperatures from both years to the service.
3. The service returns the statistics for each day and their correlation.
4. Maxima and the Python model calculate the same values, and the script confirms all three agree.
5. The script saves the results and writes a report.

If a date has a missing hour it is skipped and listed. If the service refuses a request, or any value disagrees, the run is marked failed and names the date.

- **UC-1** One documented command runs the use case from start to finish.
- **UC-2** The report opens with the answer in plain English: the ten most and ten least similar dates, with correlation and difference in daily mean.
- **UC-3** It charts both years' temperatures for the most and least similar dates, so a reader can judge the match by eye.
- **UC-4** It shows the evidence: comparisons run, values checked, agreement between the three sources, total time and service version.
- **UC-5** It states the limits: the temperatures are model estimates, correlation compares shape and not warmth, and most days share a daily cycle, so high scores are common.
- **UC-6** `README.md` presents it as the worked example, with a link to the released report. Someone new can repeat it from the saved data and get the same statistics.

## 3. Scope

- In: one statistics endpoint, input validation, exact calculation, tests, proofs of the calculation core, load testing, product, design and test strategy documents, an OpenAPI contract and example client, traceability, deployment and a runbook.
- Out: storage, historical data lookup, any use-case-specific logic.

## 4. Interface

### 4.1 Method

`QUERY` (RFC 10008), path `/v1/statistics`.

### 4.2 Encoding

Protobuf. Numbers are passed as real numbers (`double`) and converted to exact rationals before any calculation.

```proto
message Series {
  repeated double values = 1;
  optional uint32 scale = 2;  // required: decimal places, 0..9
}
message Request { Series x = 1; Series y = 2; }
```

Conversion rules:

- **CON-1** `scale` is required for each series. It states the precision, because a `double` cannot tell 0.5 from 0.50.
- **CON-2** Each value is rounded to `scale` decimal places and held as an integer numerator over 10^scale. At scale 1, 0.30000000000000004 becomes 3/10. At scale 2, 0.5 is held as 50/100.
- **CON-3** Floating-point noise is absorbed; real extra precision is not. Reject a value more than 0.001 of a unit in the last place from its rounded form (0.25 at scale 1 is an error).
- **CON-4** Reject NaN and infinity.

### 4.3 Limits

| Item | Limit |
| --- | --- |
| Length n of each array | 2 to 100,000, and equal for x and y |
| scale | 0 to 9 |
| Integer numerator (value x 10^scale) | absolute value at most 10^12 |
| Request body | at most 2 MB (2,000,000 bytes) |

### 4.4 API contract

- **API-1** `openapi.yaml`, in OpenAPI 3.2, is the published contract. It is written at design stage, before code.
- **API-2** It defines the `QUERY` operation, every request and response field with types, limits and scales, the empty mode, the `CONSTANT_SERIES` case, every error status and body, API key security, and examples.
- **API-3** Bodies are `application/x-protobuf`. The `.proto` file defines the wire format; a build check fails if its messages and the OpenAPI schemas differ in fields, types or optionality.
- **API-4** Error bodies are `application/problem+json` (RFC 9457).
- **API-5** Contract tests run against the built service and check every status, header and body against `openapi.yaml`. An undocumented response fails the build.
- **API-6** Publish the contract as a static Swagger UI page in the repository's GitHub Pages site, and provide a small example client that sends a protobuf `QUERY`. The service itself does not serve documentation, so it keeps one endpoint.
- **API-7** The design stage generates `openapi.yaml` from this spec; none is supplied. It passes an OpenAPI 3.2 validator and states the rules in sections 4 to 6, including those a schema cannot express, in its descriptions.
- **API-8** It includes this simple example as request and response, run as a contract test: x = 1, 2, 3, 4 and y = 2, 4, 6, 8 at scale 0 gives mean x 2.50, mean y 5.00, sd x 1.29 and correlation 1.000000.
- **API-9** The API key header is `X-API-Key`. Response fields are `x`, `y` and `correlation`; each series has `mean`, `median`, `mode`, `min`, `max`, `p01`, `p05`, `p95`, `p99`, `sd1`, `sd2`, `meanMinusSd1`, `meanPlusSd1`, `meanMinusSd2`, `meanPlusSd2`.

## 5. Results

Returned for each of x and y: mean, median, mode, min, max, p01, p05, p95, p99, 1st and 2nd standard deviations (1 and 2 sd) and their bands. Returned once: correlation.

| Result | Definition |
| --- | --- |
| mean | sum / n |
| median | middle of the sorted values; mean of the two middle values if n is even |
| mode | all values with the highest frequency, ascending; empty if every value occurs once |
| min, max | smallest and largest value |
| p01, p05, p95, p99 | linear interpolation at position (n-1)p in the sorted values |
| std dev | sample standard deviation (divisor n-1) |
| 2nd std dev | 2 x sd, rounded from the exact value |
| bands | mean - sd, mean + sd, mean - 2sd, mean + 2sd |
| correlation | Pearson coefficient of x and y |

If x or y is constant, correlation is undefined: return no value and the reason `CONSTANT_SERIES`.

## 6. Accuracy

- **ACC-1** All calculation is exact arithmetic on rational numbers. Nothing is rounded between steps.
- **ACC-2** Each result is rounded once, half to even, when it is output, to `scale + 2` decimal places (scale 2 gives 4). Correlation uses `max(scale_x, scale_y) + 2`, and at least 6.
- **ACC-3** Results are returned as scaled integers, each with its scale, so none is rounded again in transit.
- **ACC-4** Floating point is used only to receive input. No floating point in calculation or output.
- **ACC-5** Input validation must guarantee the extra places always fit. Check both limits in section 4.3 before any calculation, and test at the boundaries.

| scale | Largest absolute input | Result places |
| --- | --- | --- |
| 0 | 1,000,000,000,000 | 2 |
| 2 | 10,000,000,000 | 4 |
| 6 | 1,000,000 | 8 |
| 9 | 1,000 | 11 |

Within these limits every scaled result fits in `sint64`.

Standard deviation and correlation are usually irrational, so "exact" means correctly rounded to the output precision. Use integer square roots, and compute the bands from the exact values, not from an already rounded mean or standard deviation.

Integer sizes: with the limits above, sums and sums of squares fit in `i128`. The correlation and rounding steps need more than 256 bits, so use a wider integer type.

## 7. Performance and operation

- **PERF-1** Accept and correctly complete 1,000 requests in flight at once, including 1,000 at n = 100,000.
- **PERF-2** With 1,000 maximum-size requests in flight, p99 time from last byte received to response is under 5 seconds (a target, not yet benchmarked). Tested on a MacBook Air M2 with 16 GB. It has no fan, so record whether it throttles during sustained load. Load tests run over localhost on the same Mac, so they do not measure real network performance and the load tool shares the cores. A maximum request is about 1.6 MB, so 1,000 of them take about 13 seconds just to arrive over 1 Gbit.
- **PERF-3** Network threads only receive and send. Decoding, hashing, validation and calculation run on a bounded worker pool, scheduled by lane (LANE-1 to LANE-9).
- **PERF-4** Capacity is 1,000 requests in flight of any size, plus 100 more reserved for small requests (LANE-6). The service's memory ceiling is 8 GB. Beyond any of these, reject with 503 rather than run out.
- **PERF-5** The `launchd` file sets the open file limit to 4,096, soft and hard, and the load driver's script raises its own. The service logs the limit at start-up, and fails to start if it is below the connection cap plus 100.
- **PERF-6** Release builds use full link-time optimisation (`lto = "fat"`), `codegen-units = 1` and `opt-level = 3`. Benchmarks and volume tests use this build.
- **PERF-7** `criterion`, a test-only dependency, benchmarks each calculator and the whole request. A baseline measured on the target Mac is committed. The local gate fails if a result is more than 10% slower, confirmed by a second run, unless Jon accepts a new baseline.
- **PERF-8** Profile with `samply` and record the findings in `DESIGN.md` before any further optimisation. No custom memory allocator or hand-written SIMD is added without a measured need. `unsafe` stays forbidden.
- **OPS-1** TLS, timeouts, structured logs (never the array contents), metrics, graceful shutdown.
- **OPS-2** Callers authenticate with an API key in a request header; a missing or invalid key gets 401. Each key has a configurable limit on requests in flight, 1,000 by default, and gets 429 when it is exceeded.
- **KEY-1** A command-line tool issues API keys: at least 256 random bits, shown once, each with a key ID and an optional expiry.
- **KEY-2** The server's key file holds only key IDs, SHA-256 hashes, limits and expiry, readable only by the service account. Keys are compared in constant time and never logged.
- **KEY-3** Rotation: a caller can hold two valid keys at once. Revoking or adding a key takes effect on reload, without a restart.
- **OPS-3** Liveness and readiness checks on a separate admin port that is not exposed to callers.
- **TLS-1** TLS 1.3. On the Mac, certificates come from a local certificate authority (`mkcert`).
- **TLS-2** Certificate and private key paths are set in configuration, so real certificates can replace them without a code change. The private key is readable only by the service account and is never committed.
- **TLS-3** Replaced certificates take effect on reload, without a restart. The service logs a warning 30 days before expiry.
- **LIM-1** HTTP/2, with HTTP/1.1 accepted. HTTP/3 is out of scope.
- **LIM-2** Defaults, all configurable:

| Setting | Default |
| --- | --- |
| Time to receive headers | 5 s |
| Time to receive the body | 30 s |
| Total request time | 60 s |
| Idle connection | 60 s |
| Result cache memory | 256 MB |
| Shutdown wait for requests in progress | 30 s |
| Open connections | 1,500 |

- **LIM-3** The API key check (401), the per-key limit (429) and the capacity check (503) are applied from the request headers, before the body is read.
- **LIM-4** Open connections to the service port are capped (LIM-2). A connection over the cap is closed at once. The admin port is not counted.
- **LIM-5** Every 429 and 503 response carries `Retry-After` in whole seconds, 1 by default and configurable.

### Size lanes

Requests wait in one of five queues, by array length n, and share one set of workers. The default is 8 workers.

| Lane | n | Workers held back from this lane and larger ones |
| --- | --- | --- |
| Very small | 2 to 100 | 0 |
| Small | 101 to 1,000 | 1 |
| Medium | 1,001 to 10,000 | 1 |
| Large | 10,001 to 50,000 | 2 |
| Very large | 50,001 to 100,000 | 2 |

- **LANE-1** A request waits in its lane as the undecoded body. Its lane comes from an estimate of n, the `Content-Length` divided by 16; without a length it is very large. The worker decodes, hashes, validates and calculates. Exact limits are still checked on the decoded arrays.
- **LANE-2** A lane's limit is the worker count less the workers held back, and at least 1. It counts the workers busy with that lane or any larger one, and is never exceeded.
- **LANE-3** A free worker takes the oldest job from the smallest waiting lane whose limit allows it. It does not sit idle while such a job waits.
- **LANE-4** A job that has waited more than 2 seconds goes next, oldest first, still within its limit. A running job is never interrupted.
- **LANE-5** Boundaries, workers held back and the maximum wait are set in the YAML file. Start-up fails unless boundaries rise, workers held back do not fall with size, none are held back from very small, and each is less than the worker count.
- **CFG-3** The YAML file sets the number of calculation workers and of network threads. Each is `auto` or a whole number from 1 to 64. Workers default to 8, the core count of the M2 Air (4 performance and 4 efficiency cores); `auto` uses the cores available. Start-up logs the values in use. A change takes effect on restart.
- **CFG-4** With fewer workers than a lane holds back plus 1, start-up fails and names the setting.
- **CFG-5** The YAML file also sets the metrics sample interval (5 seconds by default), whether network thread metrics are collected (on by default) and the worker counts compared in VOL-10 (6, 8 and 10).
- **LANE-6** The 100 reserved in-flight slots accept only requests with a `Content-Length` of at most 20 KB. A request without one is treated as large. Per-key limits still apply.
- **LANE-7** The lane changes only when a calculation runs, never its result.
- **LANE-9** A request waiting for an identical one in progress (IDM-6) does not occupy a worker.
- **LANE-8** Queue wait, queue depth, busy workers and rejections are measured per lane. These lanes are the array-size bands of OBS-6.

The scheduler is a separate component in the server shell. It chooses the next job from the queues, the busy workers and a supplied time, with no I/O. It is tested rather than proven.

#### Lane testing

- **LTS-1** Unit tests cover each boundary and the value on either side of it, every limit, the maximum wait and each invalid configuration.
- **LTS-2** Property tests over random arrivals and run times show that limits are never exceeded, every accepted job runs, and no worker idles while an eligible job waits.
- **LTS-3** Concurrency tests with `loom`, a test-only dependency, check the hand-over between queues and workers for races and deadlock.
- **LTS-4** Tests confirm that a job gives the same result in any lane, and that cancelled, timed-out and failed jobs free their worker and slot.
- **LTS-5** Mutation testing covers the scheduler. Planted faults are caught: a boundary off by one, a limit exceeded, larger jobs taken first and the maximum wait ignored.
- **LTS-6** Volume tests VOL-07 to VOL-09 pass against the deployed service, and VOL-03 still meets PERF-2.

### Client retries

Retries belong to the client. The service calls nothing else and never retries.

- **RET-1** The example client and load driver retry only 429, 503 and dropped or refused connections. Every other error is returned at once. A retry is safe because `QUERY` changes nothing.
- **RET-2** A retry waits at least `Retry-After`, if given. The wait doubles each time, with random jitter added, up to 30 seconds.
- **RET-3** At most 3 retries, configurable and able to be turned off. Then the last error is returned.
- **RET-4** The load driver reports retries separately and measures each request from its first attempt. The client guide states these rules for other callers.

- **OPS-4** Restart automatically after a crash, through `launchd`. No availability target yet; measure it while the Mac is on.
- **OPS-5** Alerts, as local Mac notifications: p99 latency above 5 s, server errors (5xx) above 1%, or service memory above 75% of its 8 GB ceiling, each for 5 minutes.
- **OPS-6** Keep logs for 14 days, rotated daily, and metrics for 30 days.
- **CFG-1** All configurable values, including capacity, limits, timeouts, cache, certificate paths, alert thresholds and retention, are set in one YAML file. Scripts generate the monitoring tools' settings from it.
- **CFG-2** The file is validated at start-up; an unknown or invalid setting stops the service with a clear message. It holds no secrets.

### Result cache

`QUERY` is already idempotent; this cache avoids repeating work for the same inputs.

- **IDM-1** A request with the same inputs as one completed in the last 5 minutes returns the stored result. The 5 minutes run from calculation and are not extended by a hit.
- **IDM-2** The key is a SHA-256 hash, taken after decoding and before validation, of the API key ID and the decoded inputs: for each of x and y, the scale (present or not), the array length and the bits of every `double`, in order. A hit skips validation and calculation.
- **IDM-3** Callers never share entries.
- **IDM-4** Authentication, rate limits, the body size limit and decoding apply to every request. Only successfully validated inputs are ever stored, so a hit has already passed validation.
- **IDM-5** Store successful results only, never the input arrays. Memory is capped (configurable), evicting the oldest first.
- **IDM-6** Identical requests in flight at the same time are calculated once. A failure is not cached.
- **IDM-7** The cache is in memory, in the server shell, and is lost on restart.
- **IDM-8** Count hits, misses and evictions in the metrics.

### Observability

- **OBS-1** Metrics in Prometheus format at `/metrics` on the admin port.
- **OBS-2** Latency: histograms of total time (last byte received to response), queue wait and calculation time, with buckets around the 5 second target.
- **OBS-3** Throughput: request count, bytes in and out, requests in flight, queue depth.
- **OBS-4** Error rate: request count by status code; error rate is derived from it.
- **OBS-5** System: process CPU, resident memory, open connections and threads.
- **OBS-6** Labels are limited to status, array-size band and key ID. Never the API key or array contents.
- **OBS-7** Dashboard in Grafana, with alerts on p99 latency, error rate and memory.
- **OBS-8** All logging and monitoring timestamps are UTC, to millisecond precision. Logs use RFC 3339 with a `Z` suffix, for example `2026-12-27T12:28:00.123Z`. Dashboards and alerts display UTC.
- **OBS-9** All logs and metrics output is valid UTF-8. Invalid bytes from a caller are escaped or replaced, never written raw.
- **OBS-10** Durations are measured with a monotonic clock, at finer than millisecond resolution.
- **OBS-11** Worker utilisation: the share of each sample interval that each calculation worker is busy, shown with queue wait per lane.
- **OBS-12** Network thread load, from the Tokio runtime's own metrics: busy share per thread and tasks waiting.
- **OBS-13** During volume tests, per-core CPU use and thermal pressure are recorded with `powermetrics`. It needs administrator rights, so Jon runs the command in `SETUP.md`; the builder never uses `sudo`.

### Write-behind logging

Writing logs must never hold up a request.

- **LOG-1** A log call puts the line on a bounded in-memory queue and returns. One dedicated thread writes the queue to the log file, using `tracing-appender`. Network threads and calculation workers never write to disk.
- **LOG-2** The queue holds 10,000 lines by default, set in the YAML file. When it is full, new lines are dropped, not waited for.
- **LOG-3** Dropped lines and queue depth are metrics. When writing resumes, one warning records how many lines were lost.
- **LOG-4** A graceful shutdown writes out the queue, within the shutdown wait (LIM-2). Lines still queued at a crash are lost; this is accepted.
- **LOG-5** A failed write, such as a full disk, never fails a request. It is counted and reported on standard error.
- **LOG-6** Each line carries the time of the event, not of the write (OBS-8), and follows the rules on keys and array contents (OBS-6, KEY-2).
- **LOG-7** Tests cover a full queue, a slow or failing disk, shutdown with lines queued, and rotation while writing. Request latency does not rise when log writing is stalled.

### Errors

| Case | Status |
| --- | --- |
| Malformed protobuf | 400 |
| Missing or invalid API key | 401 |
| Rate limit exceeded | 429 |
| Body too large | 413 |
| Method other than QUERY | 405 |
| Unknown path | 404 |
| Headers or body not received in time | 408 |
| Unexpected internal failure or total request time exceeded | 500 |
| Wrong or missing content type | 415 |
| Unequal lengths, n, scale or value out of range, a missing scale, or a CON-3 or CON-4 rejection | 422 |
| Over capacity | 503 |

## 8. Dependencies

- **DEP-1** The calculation core uses the Rust standard library only, including its own wide-integer operations.
- **DEP-2** The server shell may use external crates: `tokio`, `axum` (on `hyper`), `rustls`, `prost`, `tracing`, `tracing-subscriber`, `tracing-appender` (write-behind logging, LOG-1), `time`, `sha2`, `serde`, `serde_json` (for RFC 9457 error bodies), a maintained YAML parser (chosen at design), `metrics`, `metrics-exporter-prometheus`, `metrics-process`. Any addition needs a stated reason.
- **DEP-3** Pin versions: commit `Cargo.lock` and build with `--locked`. Pin the Rust toolchain in `rust-toolchain.toml`.
- **DEP-4** `cargo audit` runs on every build and on a schedule; a known vulnerability fails the build.
- **DEP-5** These Claude plugins must be installed before work starts, from the open source (Apache-2.0) repository <https://github.com/JonBelinfante/deterministic-standards-checker>:

| Plugin | Release tag | Applies to |
| --- | --- | --- |
| `python-standard` | `python-v1.1.0` | Every Python file, including the independent model |
| `bash-standard` | `v1.2.0` | Every bash script, including hooks, deployment and tests |
| `markdown-standard` | `markdown-v0.4.0` | Every Markdown document, including this spec |

- **DEP-6** A set-up check confirms the three plugins, their versions and their published SHA-256 checksums, and that Python 3.12 or later is present. If anything is missing or different, the build stops with a clear message; it never skips the check.
- **DEP-7** All Python, bash and Markdown files must conform. The checkers run before each commit and in the full gate (LOC-4), and any exit code other than 0 blocks. Fix the file: the checkers have no waivers, so a wrong rule is fixed in a new checker release, and moving to it needs Jon's approval (AGT-6).
- **DEP-8** Each plugin is installed from a clone of the repository at its release tag, as `SETUP.md` step 4 shows.
- **DEP-9** These tools are also installed before work starts, at versions recorded in `config/tools.yaml`. The set-up check (DEP-6) confirms every one:

| Group | Tools |
| --- | --- |
| Base | Git, GitHub CLI, Bash 5, Python 3.12 or later, Claude Code |
| Rust | stable and nightly toolchains, `cargo-llvm-cov`, `cargo-mutants`, `cargo-fuzz`, `cargo-audit`, `cargo-deny`, `lizard` |
| Proof | Lean 4, Aeneas, Charon |
| Validation | Maxima |
| Profiling | `samply` |
| Security | `mkcert`, `testssl.sh`, a secret scanner named in `DESIGN.md` |
| Monitoring | Prometheus, Grafana |

- **DEP-10** Jon sets up, before AS-04a, the access that Claude needs to review the pull request on GitHub (AGT-8). Any key is held as a GitHub secret, never in the repository.

## 9. Build and release

- **BLD-1** Code is hosted on GitHub. One local command builds, tests, proves and validates everything.
- **BLD-2** Work is on a feature branch. Nothing is committed or pushed until the checks in AGT-5 pass; hooks enforce it.
- **BLD-3** GitHub Actions repeats the checks on macOS, except those in LOC-7, and branch protection requires them to pass before a merge to `main`.
- **BLD-4** Releases use semantic versioning and are tagged.
- **BLD-5** Pin the Lean, Aeneas and Charon versions, as well as Rust.
- **BLD-6** Start-up rule: until AS-04a is complete, a ticket commits when the checks that exist so far pass. AS-04a then runs both agents over every earlier commit, and their findings are fixed before the next ticket. From then on BLD-2 applies in full.
- **BLD-7** One GitHub account is used, as this is an experiment. The builder runs in Jon's macOS account and uses Jon's GitHub login, which has administration rights. Branch protection on `main` requires a pull request, the required checks and no force push. Permission rules and hooks block the builder from merging, pushing to `main` or changing repository settings. GitHub cannot tell the builder from Jon, and the builder can reach whatever Jon's account can, so these are barriers, not proof, and `REPORT.md` says so.

### Local deployment and pre-merge gate

| Purpose | Address |
| --- | --- |
| Service (TLS) | `https://localhost:8443` |
| Admin: health and metrics | `http://localhost:8444` |

- **LOC-1** Both ports are settings in the YAML file with these defaults. They listen on the Mac's loopback address only. If a port is in use, the service stops with a clear message.
- **LOC-2** One command deploys the release build locally under `launchd`, waits for it to be ready and runs a smoke test. Another removes it.
- **LOC-3** End-to-end, contract, volume, security and showcase tests run against this deployed service through its port, never against an in-process copy. Unit, proof, mutation and calculator tests need no deployment.
- **LOC-4** Before a merge to `main`, one command runs the full gate locally on the final commit: set-up check, standards checks, build, unit tests, coverage, proofs, mutation tests, independent validation, benchmarks (PERF-7), deployment, then every test in LOC-3, fuzzing and the rollback rehearsal.
- **LOC-5** The gate runs from a clean checkout and stops at the first failed stage. Any change to code, tests, proofs or configuration afterwards means running it again.
- **LOC-6** The gate writes a record of each stage's result, UTC times and the Git commit ID tested. The record is not committed: it is attached to the pull request and reported as a required GitHub status on that commit. A missing or failed status, or a newer commit, blocks the merge. `REPORT.md` links to the record.
- **LOC-7** GitHub Actions repeats the checks that suit a hosted machine. Volume, soak and showcase runs are local only, because their results depend on this Mac.
- **LOC-8** Rollback means restoring the previous release build and its configuration with one command, then passing the smoke test. Before the first release it is rehearsed between two successive builds.

### Test scripts

- **SCR-1** Tests that run from outside the service, between client and deployed service, are driven by bash scripts in `scripts/tests/`: smoke, end-to-end, contract, volume, security and showcase.
- **SCR-2** The scripts start and check the tests. The example client sends the protobuf requests and the load driver creates the load, because bash is unsuited to both.
- **SCR-3** Every script conforms to `bash-standard` (DEP-5) before it is committed or run in the gate.
- **SCR-4** Each script takes its address and ports from the YAML file, stops at the first error, cleans up after itself, and returns 0 only if every check passed. It never prints an API key.
- **SCR-5** Each script writes its results to a file with UTC times, for the gate record (LOC-6).
- **SCR-6** Scripts run on Bash 5.0 or later, the baseline of `bash-standard`. macOS supplies Bash 3.2, so a newer version is installed first (for example with Homebrew) and the set-up check confirms it.

### Before the build

- **SET-1** `SETUP.md` is completed before the build starts. It covers the tools, plugins, certificates, GitHub access and the local folder. `START.md` holds the opening prompts. Both are part of this specification.
- **SET-2** Where an instruction in `SETUP.md` is wrong or incomplete, it is corrected there and committed.
- **SET-3** Set-up is complete only when `scripts/verify-setup.sh` passes and Jon has signed `setup-complete`, whose message holds its report. The script and `runtime.sh`, taken from the standards checker repository under Apache-2.0 and named in `NOTICE`, are check files in the locked record.

## 10. Code standards

### 10.1 Layers

Request: protobuf DTO, then validator, then value object, then service.
Response: service result, then translator, then protobuf DTO.

- **ARC-1** DTOs stay at the edge. The service never sees protobuf types.
- **ARC-2** Only the validator can construct a value object (private fields), so the service cannot receive unvalidated input. It applies the CON and limit rules.
- **ARC-3** The service takes value objects and returns its own result types.
- **ARC-4** The translator only maps results to DTOs; it does no calculation.

### 10.2 Quality

- **QUA-1** 100% coverage of lines, regions and functions, measured with `cargo llvm-cov`; the build fails below it. Generated protobuf code is excluded, and any other exclusion needs a stated reason. Branch coverage is reported from a nightly toolchain.
- **QUA-2** `cargo fmt --check` and `cargo clippy -- -D warnings` pass, with `clippy::pedantic` enabled.
- **QUA-3** `unsafe` is forbidden in our crates. No `unwrap`, `expect` or `panic!` outside tests; errors are typed `Result`s.
- **QUA-4** Cyclomatic complexity of every Rust and Python function is at most 8, checked in the build with `lizard`.

### 10.3 Style

- **STY-1** Prefer iterator pipelines (`map`, `filter`, `fold`, `collect`), and avoid collecting intermediate results that are not needed.
- **STY-2** In the core, use them only where Aeneas can translate them; otherwise use a simple loop. Test this with a small trial before writing the core.
- **STY-3** Data is immutable by default and shared read-only. No shared mutable state in request handling without a stated reason. Local mutation, such as sorting a private copy, is allowed.

### 10.4 Calculators

- **CAL-1** Each value in section 5 has its own calculator: an independent function with its own unit tests and its own proof. This includes each percentile, each standard deviation and each band.
- **CAL-2** Shared intermediates (sum, sum of squares, sorted values, mean, variance) are not recalculated. Either pass them in as optional values or cache them; the coder chooses and records the choice in `DESIGN.md`.
- **CAL-3** A calculator gives the same result whether an intermediate is supplied or computed by itself.
- **CAL-4** Each intermediate has its own type, built only by its calculator, so a wrong value cannot be passed in. It is never rounded.
- **CAL-5** Any cache of intermediates lasts for one request only. Nothing is shared between requests, apart from the result cache (IDM-1 to IDM-8).

### 10.5 Readability and review

- **REV-1** One ticket is one commit on a single feature branch, with at most 400 changed lines of hand-written Rust, tests included. Generated code, lock files and proof scripts are not counted. A larger ticket is split.
- **REV-2** Each commit holds its code, tests, proofs and documents together, passes all checks and shows something that can be checked.
- **REV-3** Its message says what changed, why, which requirement IDs it covers and how it was verified.
- **REV-4** There is one pull request, raised after all tickets and checks are complete. Claude reviews it; no human code review is required. Jon merges it once the review and checks pass and he has accepted the product (ACP-2).
- **REV-5** Code must still be readable by a human: clear names, documented public items, comments that explain why, one purpose per module, functions of at most 50 lines, files of at most 300 lines (except files that a tool generates and the build compares byte for byte), and no dead or commented-out code.
- **REV-6** Each theorem has a plain English statement beside it.
- **REV-7** A review checklist in the repository is used by the agents and the final review.

### 10.6 Checking agents

- **AGT-1** Scripts decide everything that can be measured (build, tests, coverage, complexity, proofs, audit). No agent can overrule a failed script.
- **AGT-2** A validation agent checks that the work meets the requirement IDs it claims and breaks no article of the constitution, and that nothing required is missing.
- **AGT-3** A verification agent checks that tests would fail if the behaviour were wrong, that each theorem states its requirement, and that there is no `sorry`, added axiom or unexplained exclusion.
- **AGT-4** Both run in fresh contexts, separate from the agent that wrote the work, and report findings without editing it.
- **AGT-5** Hooks run the scripts and both agents before each commit. Before a push, the scripts run again in full, and every commit being pushed must have a saved passing verdict from both agents. Any open finding blocks it.
- **AGT-6** After AS-04a, Jon approves the locked record once, by confirming a plain list of the thresholds and checks; no code review. The builder cannot then change check scripts, thresholds, hooks or agent instructions, and the build fails on any difference from the record. A change needs Jon's approval again. The record is `config/locked.sha256`, in `shasum` format, listing `CONSTITUTION.md`, `SPEC.md`, `config/allowed_signers` and every check file.
- **AGT-7** Each agent's verdict, findings and fixes are saved with the commit, as evidence for `REPORT.md`.
- **AGT-8** The final review is a fresh Claude session covering the whole pull request, commit by commit. It runs as a required GitHub check.

### 10.7 Token efficiency

- **TOK-1** The building agent is Claude Sonnet 5.6. Each ticket starts a fresh session and ends with its commit; state carries over in a short handover file.
- **TOK-2** A script builds a context pack for each ticket: the ticket, the requirements it cites, the shared rules and the files it touches. Agents do not load the whole spec.
- **TOK-3** `CLAUDE.md` holds only rules that apply to every ticket. Procedures are skills, loaded when used.
- **TOK-4** Build, test, proof and mutation scripts print a pass line or the first few failures, with full logs written to files.
- **TOK-5** Checking agents run only after the scripts pass, and receive the diff and the cited requirements. They still run in fresh contexts (AGT-4) and may read further files when a finding needs it.
- **TOK-6** Large searches go to subagents that return a summary, using Claude Haiku where the task is simple.
- **TOK-7** Use low effort for routine tickets and higher effort for proofs.
- **TOK-8** After three failed attempts at the same problem, stop and record why. For proofs, one escalation to Claude Opus is allowed first.
- **TOK-9** Tokens and attempts are recorded per ticket and summarised in `REPORT.md`. Saving tokens never skips or weakens a check.

### 10.8 Project layout

- **PRJ-1** One Cargo workspace with crates under `crates/`, named in kebab case. Versions, dependencies and lints are declared once in the workspace `Cargo.toml` and inherited.
- **PRJ-2** Libraries hold the logic in `src/lib.rs`; binaries are thin `main.rs` entry points. Modules are named for what they do, with no catch-all `utils` module, and expose as little as possible.
- **PRJ-3** Unit tests sit beside the code, integration tests in each crate's `tests/`, benchmarks in `benches/` and examples in `examples/`.
- **PRJ-4** Public items have rustdoc comments, with runnable examples where useful; documentation builds without warnings.
- **PRJ-5** Public APIs follow the Rust API Guidelines. `rustfmt.toml`, `clippy.toml` and `rust-toolchain.toml` are committed, with the current stable edition.

Proposed layout, to be confirmed in `DESIGN.md`:

```text
Cargo.toml  Cargo.lock  rust-toolchain.toml  rustfmt.toml  clippy.toml  deny.toml
crates/
  stats-core/      calculators and conversion, no dependencies
  stats-server/    HTTP, validation, translation, cache, security
  stats-client/    example client and load driver
  stats-keys/      key management tool
  stats-harness/   runs the calculators on data files (IND-8)
model/  independent Python model, added when the build is complete (IND-18)
proto/  api/  proofs/  fuzz/  testdata/  results/  config/  scripts/  deploy/  docs/
.github/  .claude/  README.md  SECURITY.md  CONTRIBUTING.md  LICENSE-MIT  LICENSE-APACHE  CITATION.cff  NOTICE
CONSTITUTION.md  SPEC.md  SETUP.md  START.md
```

## 11. Verification

### 11.1 Proof (Lean 4, via Aeneas)

The calculation core is a separate crate: pure, safe, synchronous Rust with no I/O. Prove:

1. No panic and no overflow for any input within the limits.
2. Each result equals its mathematical definition in section 5, rounded as in ACC-2.
3. Correlation, when defined, lies in [-1, 1].
4. Reordering (x, y) pairs together does not change any result.
5. Each calculator meets its own definition, with and without supplied intermediates (CAL-3).
6. Input conversion meets CON-2 and CON-3. The shell passes each `double` as its raw 64 bits, and the core converts it using integer arithmetic only.

No `sorry` and no added axioms. Big-integer code is written in the core and proven like any other calculation.

**Not covered by proof:** HTTP, protobuf decoding, reading the raw bits of each `double`, configuration, the cache, concurrency, the compiler and the hardware. These are tested.

There is no tests-only fallback: a calculation that cannot be proven fails the release.

### 11.2 Test

- Unit tests for boundaries: n = 2 and 100,000, odd and even n, constant series, ties in mode, extreme values, every scale.
- Differential tests against the builder's exact reference (Python `fractions` and `decimal`).
- Property tests and fuzzing of the decoder, converter and validator, including noisy values such as 0.1 + 0.2 and values with real extra precision.
- Tests that moving a value from x to y, or changing a scale, changes the cache key, and that invalid input is never served from the cache.
- Tests that a cached result matches a fresh one, expires after 5 minutes and is never returned to another caller.
- PERF tests use distinct inputs so the cache cannot flatter them; cache hits are measured separately.
- Tests for API key rejection (401), per-key limits (429) and the health checks.
- Tests that log timestamps match OBS-8 and that invalid input bytes still produce valid UTF-8.
- Tests for each LIM-2 timeout, including a deliberately slow upload.
- Contract tests for API-3 and API-5.
- Load tests over localhost on an Apple Silicon Mac, for PERF-1 to PERF-4.

### 11.3 End-to-end scenarios

A real client calls the deployed service over TLS with `QUERY` and protobuf. Each scenario checks status, body, logs and metrics.

| ID | Scenario | Expected |
| --- | --- | --- |
| E2E-01 | x = 1, 2, 3, 4 and y = 2, 4, 6, 8 at scale 0 | 200; mean x 2.50, median x 2.50, p95 x 3.85, sd x 1.29, mean y 5.00, correlation 1.000000 |
| E2E-02 | y falls as x rises in a straight line | Correlation -1.000000 |
| E2E-03 | Weather-like data: negative values, decimals, ties | Every field equals the Python reference |
| E2E-04 | One constant series | 200; `CONSTANT_SERIES`, other results present |
| E2E-05 | n = 2 and n = 100,000 | 200, equal to the reference |
| E2E-06 | n = 1, n = 100,001, unequal lengths, NaN, wrong scale | 422 with the documented error |
| E2E-07 | Missing, wrong, expired or revoked key | 401 |
| E2E-08 | Same request twice, then after 5 minutes | Identical results; miss, hit, miss |
| E2E-09 | Key rotated while the service runs | New key works and revoked key fails, without restart |
| E2E-10 | Service killed, then stopped during requests | Restarts automatically; a graceful stop completes requests in progress |

### 11.4 Volume tests

A load driver built on the example client sends distinct, seeded requests and checks a sample of answers against the reference. It runs on the same Mac as the server, over localhost.

| ID | Test | Load | Pass |
| --- | --- | --- | --- |
| VOL-01 | Baseline | 1 request in flight; n = 100, 2,500, 100,000 | Figures recorded |
| VOL-02 | Ramp | 10, 100, 500, 1,000 in flight at each size | No errors or wrong answers |
| VOL-03 | Peak | 1,000 in flight at n = 100,000 | PERF-1, PERF-2 and PERF-4 met |
| VOL-04 | Soak | 100 in flight for 1 hour | No errors; memory does not keep growing |
| VOL-05 | Overload | 1,200 very large in flight using two keys, then one key over a limit configured below capacity | 503 and 429 respectively; service recovers |
| VOL-06 | Cache | Repeated inputs | Hit and miss latency reported separately |
| VOL-07 | All lanes together | 100 very large in flight, with a steady flow in each of the other four lanes | No errors; p99 under 1 s for very small and small, 2 s for medium, 5 s for large and very large |
| VOL-08 | Reserved slots | 1,000 very large in flight from one key, then small requests from a second | Small requests accepted; a further very large request gets 503 |
| VOL-09 | No starvation | Very small requests saturating the workers, with a few very large ones | Every very large request completes, within its lane's wait and run time limits |
| VOL-10 | Worker count | VOL-03 and VOL-07 at each worker count in CFG-5 | Throughput, latency and per-core figures recorded; the best count that meets all targets becomes the default |

If VOL-07 or VOL-03 fails, lane limits or boundaries are tuned, the change is recorded in `DESIGN.md`, and VOL-02, VOL-03 and VOL-07 to VOL-09 are run again. Latency targets are not relaxed without Jon's agreement.

### 11.5 Security tests

| ID | Check | Pass |
| --- | --- | --- |
| SEC-01 | Every request without a valid key, including other methods and paths | Refused; nothing calculated or cached |
| SEC-02 | Key storage, logs, metrics, errors and repository | No plain key or private key present |
| SEC-03 | One key trying to read another's cached results | Impossible |
| SEC-04 | TLS versions, certificates and plain HTTP (`testssl.sh`) | Only TLS 1.3; plain HTTP refused |
| SEC-05 | Service and admin ports from another machine | Both unreachable |
| SEC-06 | Oversized, malformed, slow and flooding requests | Refused within limits; no crash |
| SEC-07 | Fuzzing of decoding and validation, at least 1 hour each | No crash or hang |
| SEC-08 | `cargo audit`, `cargo deny`, secret scan | No known vulnerability, banned licence or secret |
| SEC-09 | Code and configuration security review | No high or critical finding open |

Testing cannot show that there are no vulnerabilities. The bar is that all checks pass and no known serious finding is open.

### 11.6 Independent validation of the calculations

The Python reference in section 11.2 is written by the builder, so it does not count as independent. Two sources check the calculators:

| Source | Role |
| --- | --- |
| Maxima, an existing open source algebra system | Independent authority: its calculations were written outside this project |
| Python model (IND-1) | Second check, written by a separate agent |

- **IND-1** The project writes an independent Python model to verify the calculators, using only the standard library (`fractions`, `math.isqrt`). A separate agent writes it in a fresh context from sections 5 and 6 only, without access to the service's code or tests.
- **IND-2** The model (`model/`), its data and expected results (`testdata/expected/`) are committed to a `model` branch of the same repository before the first comparison. It is written only when the build is complete (IND-16) and is not pushed until it is merged (IND-18).
- **IND-3** It uses no floating point, so no `statistics` functions that return `float`. Read data as text into `Fraction`. A spreadsheet may also be used to check small cases by eye, within its floating point precision; it is not the model of record.
- **IND-4** Data covers hand-picked edge cases, seeded random arrays at several sizes and scales, and the real weather data in section 11.8.
- **IND-5** Every value matches exactly at the output places. Each difference is traced to the service, the model or an unclear definition, and recorded.
- **IND-6** Mean and standard deviation also match the NIST StRD univariate certified values within the service limits.
- **IND-7** Data, results and the service version are reported in `REPORT.md`. The release fails on any unresolved difference.
- **IND-8** The model validates the calculators only: it takes arrays and scales and returns the results. It has no HTTP, protobuf, validation, security or caching. A small harness runs the Rust calculators on the same input files, without the service.
- **IND-9** The model conforms to `python-standard` (DEP-5), run locally: the same code and rules always give the same result. It has its own tests with 100% coverage.
- **IND-10** The model is fully testable: each value in section 5 is its own pure function with no file access, shared state, clock or randomness; reading and writing files sits in a thin separate entry point. Every function has its own tests, with expected values worked out from the definitions, and line and branch coverage is 100%.
- **IND-11** Maxima, at a pinned version, calculates mean, median, min, max, percentiles, variance, standard deviation, bands and correlation, including its sign, from exact fractions. Its `descriptive` package is used where it has the function; formulas are written out only where it does not.
- **IND-12** A small script passes data to Maxima and rounds its exact answers to the output places, half to even. Square roots are rounded by exact comparison, not from a decimal approximation. The script has its own tests, because it is project code and not independent.
- **IND-13** Mode is checked with Python's `statistics.multimode`, treating "every value occurs once" as empty to match section 5.
- **IND-14** Every value must agree across the Rust calculators, Maxima and the Python model. Where they differ, the definition in section 5 decides, not a majority.
- **IND-15** Most Maxima cases use up to 2,500 values, with at least one of 100,000, which took about 2 minutes in a trial. Maxima runs as a separate tool and is not bundled.
- **IND-16** The model and the expected results are written only after every calculator is complete and passes the builder's own tests and proofs. A fresh Claude session writes them in a separate clone of `main`, which holds no service code, adding only the weather data from the build. They do not exist while the builder writes the calculators. This independence rests on the order of work and a fresh context, not on access control, because both run in Jon's account.
- **IND-17** The comparison script, part of the model, puts inputs in `~/sourceCode/stat-calcs-local/inputs`. The builder's harness writes its results to `outputs`. The script compares them and writes to `verdicts` only a pass, or the failing case, series and field.
- **IND-18** When every calculator is complete and the comparison has passed through the local folder, Jon merges the `model` branch from its clone into the feature branch and pushes it, keeping its history. The comparison then runs again on that commit, and the full gate includes it from AS-45. A later change needs the gate run again, with a new seed (IND-19).
- **IND-19** The full gate also compares all three sources on fresh random data, never seen during the build. The seed is chosen when the gate runs and recorded, so the run can be repeated. A difference fails the gate.

#### Validation strategy

- **IMV-1** `MODEL-VALIDATION.md` is drafted with the design and test documents, before any calculator is written.
- **IMV-2** It says what independence means here, who or what produced each source, what each one covers, and what they share that could hide a common error.
- **IMV-3** It lists, for each value in section 5, the sources that check it, the data used and the pass rule, with no value left to the builder's reference alone.
- **IMV-4** It sets how data is chosen, when expected results are fixed, how the order of work keeps them from the builder, and how differences are investigated.
- **IMV-5** It explains how this evidence combines with the Lean proofs, tests and mutation testing, and what remains unproven.
- **IMV-6** `DESIGN.md` includes the validation tools and data flow, `TEST-STRATEGY.md` includes the checks, and `DELIVERY.md` has tickets for them. The comparison runs when all calculators are complete (IND-16).

### 11.7 Mutation testing

Mutation testing makes small deliberate changes to the code and checks that a test fails for each one.

- **MUT-1** `cargo mutants` covers the calculation core, validator, translator, result cache and lane scheduler.
- **MUT-2** No mutant survives. One that cannot change behaviour may be excluded, with a written reason that the verification agent checks. A timeout is investigated, not counted as caught.
- **MUT-3** Each commit tests the mutants in its changed code; a push and the release run them all.
- **MUT-4** Planted faults are always caught: divisor n instead of n-1, rounding half up, a percentile position off by one, truncation of an intermediate, x and y swapped, and a stale cached result.
- **MUT-5** Mutation results are reported in `REPORT.md`.

### 11.8 Weather comparison

The first real use: which dates had similar temperature patterns in two years. It runs as a client script, so the service gains no weather logic.

- **WX-1** Data is hourly air temperature for London N2 from Open-Meteo's historical forecast archive (Met Office UKV 2 km model). These are model estimates, not station readings. The point is 51.59, -0.17, and the values are not adjusted for height (`elevation=nan`).
- **WX-2** It compares each date in 2024 with the same date in 2025, 24 values each, as one request per date. The years are settings. 29 February is skipped, giving 365 comparisons.
- **WX-3** All times are UTC, so clock changes do not shift the hours. A date with a missing hour in either year is left out and listed.
- **WX-4** Values are read as text at the source's decimal places, and that scale is declared in the request.
- **WX-5** The report ranks dates by correlation and shows the difference in daily mean beside it, because correlation measures shape and not warmth. A constant day is shown as undefined.
- **WX-6** Every result also matches the independent sources (IND-14).
- **WX-7** Hourly Heathrow station data (Meteostat station 03772) for a sample of dates is compared with the model estimates, and the differences are reported. Its terms of use are checked first; if they do not allow this use, Met Office MIDAS Open is used for the dates it covers.
- **WX-8** The downloaded data is saved with its source, date and licence, so results can be repeated. The Met Office and Open-Meteo are credited. The London data, `testdata/weather` files made from it and published weather results are licensed CC BY-SA 4.0; the Heathrow data is CC BY 4.0, crediting Meteostat.

### 11.9 Storing test data and results

Plain files under version control; no database. The service itself still stores nothing (section 3).

| What | Where | Format |
| --- | --- | --- |
| Raw weather download | `testdata/weather/raw/` | As received, never edited |
| Cleaned weather data | `testdata/weather/hourly.csv` | `time_utc, temperature_c` |
| Other test arrays | `testdata/cases/` | CSV, with the scale and random seed in a JSON file beside each |
| Expected results | `testdata/expected/` | CSV |
| Weather comparison results | `results/weather/<run>/comparison.csv` | One row per date |
| Run details | `run.json` beside each result | JSON |

- **DAT-1** Numbers are stored as decimal text exactly as calculated, never as floating point. Files are UTF-8 and times are UTC.
- **DAT-2** Every data file has a SHA-256 checksum in a manifest, checked before each run. The manifest gives source, download time and licence.
- **DAT-3** A script turns raw data into cleaned data, so it can be rebuilt.
- **DAT-4** Each comparison row holds the date, both daily means, the difference, the correlation or `CONSTANT_SERIES`, and whether the independent sources agreed.
- **DAT-5** `run.json` records the UTC start and finish, service version, commit ID, Maxima and Python versions and the data checksums. A run never overwrites an earlier one.
- **DAT-6** Expected results do not exist until the build is complete (IND-16). After that the builder is instructed not to read them, and the comparison tells it only which case and value failed.
- **DAT-7** Run results are not committed. Those for a release are attached to the GitHub release; other runs stay on the Mac. No keys or secrets are saved with them.
- **DAT-8** Each input case is `<case>.csv`, with columns `x,y`, and `<case>.json`, with `scale_x` and `scale_y`. Each output is `<case>.csv` with columns `series,field,value`: series `x`, `y` or `both`, field names from API-9, values as decimal text at their output places, modes joined by `;` and empty when there is none, and `CONSTANT_SERIES` for an undefined correlation.

## 12. Lifecycle and deliverables

Delivered in this order. Each stage is complete and committed before the next starts, except that the trials of stage 5, and trials added under DEL-3, may run before stages 1 to 4 are complete.

| Stage | Deliverable | Must contain |
| --- | --- | --- |
| 1 | `PRODUCT.md` (requirements), bound by `CONSTITUTION.md` | Problem, users, requirements, outcomes, measures, non-goals, business value, operating cost, risks, observability expectations (section 2.4) and the showcase use case (section 2.5) |
| 2 | `DESIGN.md`, `openapi.yaml`, `.proto` | Decisions with reasons and rejected options; data structures; interfaces; concurrency model; proof statements and approach; Mermaid diagrams of components, request flow, data types and deployment |
| 3 | `TEST-STRATEGY.md`, `MODEL-VALIDATION.md` | Test levels, tools, data, environments, entry and exit criteria, risks, and a planned test or proof for every requirement; the independent validation strategy (IMV-1 to IMV-6) |
| 4 | `DELIVERY.md` (delivery plan) | Jira-style tickets as defined below |
| 5 | Feasibility trial | Aeneas on a slice of the core, and `QUERY` through `axum`; findings recorded in `DESIGN.md` |
| 6 | Code, proofs and tests | Sections 4 to 11, built in the increments and tickets of `DELIVERY.md` |
| 7 | Deployment | Release build running as a service on an Apple Silicon Mac, smoke test, rollback, and a runbook |
| 8 | `TRACE.md` and `REPORT.md` | Evidence of what was achieved |

### Delivery plan

- **DEL-1** Create `DELIVERY.md` only after the requirements, design and test strategy documents are complete.
- **DEL-2** Each ticket is in Jira style: ID, title, type (epic, story or task), description, requirement IDs, dependencies, steps, expected outcome and acceptance criteria.
- **DEL-3** Start from section 16 and refine it using the design and test strategy. Tickets may be split or added, but no requirement or check may be dropped.
- **DEL-4** Every requirement ID appears in at least one ticket, dependencies have no cycle, and each ticket meets REV-1 and REV-2.

### Ticket tracking and workflow

- **TRK-1** Tickets are tracked in GitHub Issues: one issue per ticket in `DELIVERY.md`, with sub-issues for epics, a milestone per increment and a Projects board.
- **TRK-2** A script creates the issues from `DELIVERY.md` and can be rerun without creating duplicates. Tickets completed before then are added as Done with their commits.
- **TRK-3** Each ticket moves through these states:

| State | What happens | Leaves when |
| --- | --- | --- |
| To do | Written and waiting | Its dependencies are Done |
| In progress | Fresh session with the context pack; code, tests, proofs and documents | The builder considers the acceptance criteria met |
| Checking | Scripts, then the validation and verification agents | All pass with no open finding |
| Done | Commit and push; evidence noted; `TRACE.md` and handover file updated | Final |
| Blocked | Three failed attempts, or waiting on Jon | The reason is resolved |

A failed check returns the ticket to In progress. Blocked follows TOK-8.

- **TRK-4** A script makes every state change and adds an issue comment with the old and new state, the UTC time to the millisecond (OBS-8), and the reason if failed or blocked.
- **TRK-5** Each commit message carries its issue number. The Done comment records the commit ID, files and lines changed, check results, attempts and tokens used.
- **TRK-6** History is added to, never rewritten. Branches are not force-pushed or squashed, so recorded commit IDs stay valid.
- **TRK-7** Issues stay open until the pull request merges; the board shows progress meanwhile.
- **TRK-8** `REPORT.md` includes, per ticket, start and finish times, time in each state, attempts, tokens and commits, generated from these records.

## 13. Traceability and definition of done

`TRACE.md` maps every requirement ID, and every row of the interface, limit, result and error tables, to its design element, its test or proof, and the latest result.

Done when all of these hold:

- **DOD-1** Every item in `TRACE.md` has a passing test or a checked proof; none is blank.
- **DOD-2** `REPORT.md` shows each item in the test strategy as achieved, with evidence: coverage, proof, load test and audit output.
- **DOD-3** Section 10 code standards are met.
- **DOD-4** The deployed service passes its smoke test and meets PERF targets, and a rollback has been rehearsed.
- **DOD-5** The documents match what was built.
- **DOD-6** The full local gate (LOC-4) has passed on the exact version being merged.
- **DOD-7** `scripts/verify-release.sh` reports `COMPLETE` for both the product and the process (GRD-9), and Jon has accepted the product (ACP-2).

### Guardrails

A script decides each of these, and a failure blocks the merge. No agent can overrule one.

| ID | Guardrail | Passes only when |
| --- | --- | --- |
| GRD-1 | The specification is unchanged | `SPEC.md` matches its checksum in the locked record |
| GRD-2 | The checks are unchanged | Check scripts, thresholds, hooks and agent instructions match the locked record |
| GRD-3 | Every requirement has evidence | Every requirement ID and table row in `SPEC.md` is in `TRACE.md`, and each named test, proof or record exists and passed on this commit |
| GRD-4 | Nothing is unfinished | Every phase 1 ticket is Done, and no `todo!`, `unimplemented!`, `TODO` or `FIXME` remains |
| GRD-5 | Nothing is skipped | No ignored or disabled test, unexplained coverage or mutation exclusion, or waived check |
| GRD-6 | Proofs are whole | Every theorem builds, with no `sorry` and no axiom beyond those of Lean itself, confirmed with `#print axioms` |
| GRD-7 | Results are correct | Tests, independent validation including fresh data (IND-19), contract, end-to-end, volume and security stages all pass on this commit |
| GRD-8 | The documents work | README checks pass (RDM-4 to RDM-6) |
| GRD-13 | The constitution holds | `CONSTITUTION.md` matches the locked record, and every article has passing evidence in `TRACE.md` |
| GRD-14 | A person approved what was built | The latest `spec-approved` tag verifies against `config/allowed_signers`, and the locked documents are unchanged since it |

- **GRD-9** `scripts/verify-release.sh`, run from a clean checkout, checks GRD-1 to GRD-8, GRD-13 and GRD-14 (the product) and PRC-1 to PRC-9 (the process) against the gate record, Git history and issue records. It prints each result, then `COMPLETE` or `NOT DONE` for each of the two.
- **GRD-10** Each guardrail is shown to fail on a planted breach before it is relied on.
- **GRD-11** Jon keeps his own copy of the locked checksums, taken at approval, and checks them in his account before merging, so a change to both a check and its record is noticed. The builder runs in the same macOS account, so this is a barrier, not proof.
- **GRD-12** `REPORT.md` states what these checks do not establish: proofs cover the calculation core only, the rest is tested, security testing cannot show there are no flaws, and the builder was not isolated from Jon's account.

### Lifecycle guardrails

These show the product was built the right way. A script decides each from Git history, issue records and saved verdicts, and a failure blocks the merge. A failure about a past commit or record, which cannot be corrected without rewriting history (TRK-6), counts as passed once `DEVIATIONS.md` records it by its exact key with Jon's acceptance. That is not a waived check (GRD-5), and `REPORT.md` lists each one.

| ID | Guardrail | Passes only when |
| --- | --- | --- |
| PRC-1 | Stages ran in order | The documents of section 12, stages 1 to 4, were committed before the first calculator, and each later stage followed its predecessor, except that the trials of stage 5, and trials added under DEL-3, may run before stages 1 to 4 |
| PRC-2 | Risks were settled first | The proof and weather trials, including the go or no-go (AS-10), were Done before feature code |
| PRC-3 | Tickets followed their order | No ticket started before its dependencies were Done |
| PRC-4 | Tickets followed the workflow | Each passed through In progress, Checking and Done (TRK-3), with every block and failure explained |
| PRC-5 | Work was checked before commit | Every commit has passing script results and both agent verdicts, including the start-up commits (BLD-6) |
| PRC-6 | Commits are well formed | Each names its ticket and requirements, holds its tests and documents, and is within REV-1 |
| PRC-7 | Validation was independent | The model was written after the last calculator, from `main` and the weather data only, and committed before the first comparison |
| PRC-8 | History is intact | No force push, squash or rewritten commit, and recorded commit IDs exist |
| PRC-9 | Departures were agreed | Every departure from this spec or the plan is in `DEVIATIONS.md` with its reason and Jon's decision |

- **PRC-10** `REPORT.md` summarises each result, and says that records written by the builder show what was recorded, not proof of what happened. Server-side times from GitHub are used where they exist.

### Product acceptance

These show it is the right product.

- **ACP-1** `TRACE.md` links each outcome (OUT-1 to OUT-4) and product requirement to the tests and measurements that show it, so that nothing is built without a stated need and no need is left unmet.
- **ACP-2** Before merging, Jon runs the showcase (section 2.5) from the README and records in a pull request comment whether it answers his question. Only he accepts the product.
- **ACP-3** A rejection states what is missing. It becomes a change to the spec, approved and built through the same lifecycle.

### README

- **RDM-1** `README.md` is drafted at design stage and kept current in each ticket that changes behaviour, commands or settings.
- **RDM-2** It explains what the product does and its limits, the prerequisites, and how to build, test, deploy, roll back, remove and monitor it. It explains how to use it: getting a key, a worked request and response, errors, retries and every configuration setting. It includes the showcase (UC-6) and how to cite it (OSS-6).
- **RDM-3** It links every document: `SPEC.md`, `SETUP.md`, `START.md`, `PRODUCT.md`, `DESIGN.md`, `TEST-STRATEGY.md`, `MODEL-VALIDATION.md`, `DELIVERY.md`, `CONSTITUTION.md`, `DECISIONS.md`, `TRACE.md`, `REPORT.md`, the runbook, `openapi.yaml`, the `.proto` file, `SECURITY.md`, `CONTRIBUTING.md`, `CITATION.cff`, `NOTICE`, `DEVIATIONS.md` and the licences.
- **RDM-4** A script checks that every link resolves and that no document in the repository is left unlinked.
- **RDM-5** The commands in the README are the scripts the gate runs, or are run by it, so they cannot drift.
- **RDM-6** A fresh Claude session, given only the README and a clean checkout, builds, deploys and obtains the worked example's result. What it had to guess is fixed.

### One-shot rule

The aim is for the agent to work through all tickets in one pass, raising one pull request at the end for Claude to review (REV-4). If something cannot be met, record it in `REPORT.md` with the reason and mark the work **not done**. Never weaken a requirement, skip a test, add `sorry` or an axiom, or exclude code from coverage to get a pass.

## 14. Open source release

- **OSS-1** Licensed under MIT or Apache-2.0, at the user's choice, with both licence files.
- **OSS-2** `cargo deny` checks every dependency licence on each build; one that is not on the allowed list fails it.
- **OSS-3** No keys, certificates or secrets in the repository or its history; the build scans for them.
- **OSS-4** Include `README.md`, `SECURITY.md` (how to report a flaw) and `CONTRIBUTING.md`, which says that outside code changes are not accepted.
- **OSS-5** Monitoring tools such as Grafana are run separately, not bundled or modified.
- **OSS-6** Ask users to cite the project: a `CITATION.cff` file naming Jon Belinfante, a "How to cite" section in `README.md`, and a `NOTICE` file with the attribution. Citation is a request; the licences require only that their notices are kept.
- **OSS-7** The public repository can be cloned and forked, but takes no outside pushes or code changes. Only Jon, and agents acting for him, have write access. Pull requests are restricted to collaborators in the repository settings. Issues stay open for bug reports.

## 15. Phase 2: MCP adapter

Not part of the phase 1 definition of done (section 13).

- **MCP-1** A separate MCP server that calls the service as an ordinary client, with its own API key. The service and its proofs do not change.
- **MCP-2** The tool takes file paths and column names, not arrays, plus the scale for each column.
- **MCP-3** It reads only from folders the user has allowed.
- **MCP-4** Values are parsed from the file text and checked against the declared scale before sending. It never changes a value silently.
- **MCP-5** Results are returned as decimal strings, for example "0.1500".
- **MCP-6** Done when its results match direct calls to the service for the same data, and the section 10 code standards are met.

## 16. Delivery breakdown

This is the baseline for the delivery plan (DEL-3).

Tickets follow the rules in section 10.5. Every ticket also meets REV-1 to REV-3, REV-5, REV-6 and STY-1 to STY-3, passes the build and updates `TRACE.md`.

### 16.1 Increment 0: foundations

Outcome: the pipeline, documents and main risks are settled before feature code.

**AS-01 Repository and workspace**

- Depends on: nothing
- Steps: confirm the set-up in `SETUP.md`; create the core and server crates in the existing repository; pin Rust.
- Expected: an empty workspace builds.
- Accept when: BLD-1, DEP-3, PRJ-1 to PRJ-5, SET-1, SET-2 and SET-3 met.

**AS-02 Local build command**

- Depends on: AS-01
- Steps: one command for format, lint and tests; add the set-up check, the tool list and the three standards checker plugins.
- Expected: one result, pass or fail.
- Accept when: QUA-2, QUA-3 and DEP-5 to DEP-9 enforced; a missing plugin or tool stops the build.

**AS-03 Quality and security gates**

- Depends on: AS-02
- Steps: add coverage, complexity, mutation, audit, licence and secret checks.
- Expected: a breach fails the build.
- Accept when: QUA-1, QUA-4, DEP-4, OSS-2, OSS-3, MUT-1 to MUT-3 each shown to fail on a planted breach.

**AS-04 GitHub checks**

- Depends on: AS-03
- Steps: feature branch, pre-commit and pre-push hooks, Actions, branch protection, review checklist.
- Expected: unchecked code cannot reach `main`.
- Accept when: BLD-2, BLD-3, BLD-7, REV-7 met; Jon has added branch protection, and a merge attempted by the builder is blocked.

**AS-04a Checking agents**

- Depends on: AS-04
- Steps: write the validation and verification agents, connect them to the hooks and lock the check files, `CONSTITUTION.md` and `SPEC.md`; write the trace, product and lifecycle guardrail checks.
- Expected: faults are caught before commit, without a human.
- Accept when: PRC-1 to PRC-9 checks written and each shown to fail on a planted breach; GRD-1, GRD-2, AGT-1 to AGT-7, BLD-6 and DEP-10 met; each agent catches a planted fault (missing requirement, hollow test, wrong theorem, edited threshold); Jon has approved the locked record.

**AS-04b Token controls**

- Depends on: AS-04a
- Steps: write the context pack script, `CLAUDE.md`, skills, quiet script output, retry limit and token log.
- Expected: each ticket runs with only the context it needs.
- Accept when: TOK-1 to TOK-9 met; a sample pack holds every requirement its ticket cites.

**AS-05 Product document**

- Depends on: AS-04b
- Steps: write `PRODUCT.md` from section 2, referring to `CONSTITUTION.md`.
- Expected: purpose and measures agreed.
- Accept when: passes the validation agent.

**AS-06 Design document**

- Depends on: AS-05
- Steps: write `DESIGN.md` with diagrams, decisions and proof statements.
- Expected: no open design questions.
- Accept when: every requirement has a design element.

**AS-07 API contract**

- Depends on: AS-06
- Steps: write `openapi.yaml` and `.proto`; add the difference check.
- Expected: the interface is fixed.
- Accept when: API-1 to API-4 and API-7 to API-9 met.

**AS-07a Model validation strategy**

- Depends on: AS-07
- Steps: write `MODEL-VALIDATION.md`; add its tools and data flow to `DESIGN.md`.
- Expected: how the calculations will be independently confirmed is settled before they are written.
- Accept when: IMV-1 to IMV-5 met.

**AS-08 Test strategy**

- Depends on: AS-07a
- Steps: write `TEST-STRATEGY.md`.
- Expected: each requirement has a planned check.
- Accept when: no requirement ID unmapped.

**AS-08a Delivery plan**

- Depends on: AS-08
- Steps: write `DELIVERY.md` from section 16, the design and the test strategy.
- Expected: the remaining work is planned in small, ordered tickets.
- Accept when: DEL-1 to DEL-4 and TRK-1 to TRK-6 met.

**AS-08b README draft**

- Depends on: AS-08a
- Steps: draft `README.md` from the design; add the link check.
- Expected: a reader can see how the product will be built, deployed and used.
- Accept when: RDM-1 and RDM-4 met; planned documents are listed.

**AS-09 Trial: proof toolchain**

- Depends on: AS-03
- Steps: translate and prove one small function; add proofs to the build.
- Expected: the toolchain works on the Mac.
- Accept when: BLD-5 met; proof runs in the build.

**AS-10 Trial: hardest proofs (go or no-go)**

- Depends on: AS-09
- Steps: prove a slice of wide-integer multiply and integer square root; try iterator style.
- Expected: feasibility known early.
- Accept when: no `sorry`; findings recorded, including STY-2. On failure, stop and redesign.

**AS-11 Trial: QUERY**

- Depends on: AS-01
- Steps: serve a `QUERY` through `axum`.
- Expected: the method works.
- Accept when: recorded in `DESIGN.md`.

**AS-11b Trial: weather data**

- Depends on: AS-01
- Steps: download sample hours for London N2 in 2024 and 2025 and for Heathrow; check coverage, gaps, decimal places and terms.
- Expected: the showcase data is known to exist and be usable.
- Accept when: findings recorded in `DESIGN.md`; WX-1 and the WX-7 source confirmed, or a change agreed with Jon.

### 16.2 Increment 1: thin end-to-end slice

Outcome: the mean of x and y, proven, served and callable.

**AS-11a Weather data**

- Depends on: AS-08a, AS-11b
- Steps: download the weather data in full, clean it and record its checksums.
- Expected: the showcase data is saved and repeatable.
- Accept when: WX-1, WX-3, WX-4, WX-8 and DAT-1 to DAT-3 met.

**AS-12 Input conversion**

- Depends on: AS-08a, AS-10
- Steps: convert raw bits to scaled integers; prove it.
- Expected: exact input without floating point.
- Accept when: CON-1 to CON-4, ACC-4 and proof statement 6 met.

**AS-13 Validator and value objects**

- Depends on: AS-12
- Steps: apply limits; build value objects.
- Expected: only valid input reaches the core.
- Accept when: ARC-2 and ACC-5 met.

**AS-14 Wide integers**

- Depends on: AS-10
- Steps: add only the operations needed; prove them.
- Expected: a small proven library.
- Accept when: DEP-1 met; no overflow or panic.

**AS-15 Sum, mean and rounding**

- Depends on: AS-13, AS-14
- Steps: write calculators and output rounding; prove them.
- Expected: an exact mean.
- Accept when: ACC-1 to ACC-3, CAL-3, CAL-4 met; DAT-8 met; the harness (IND-8) runs and the mean agrees with the builder's reference.

**AS-16 Configuration file**

- Depends on: AS-02
- Steps: load and validate YAML.
- Expected: settings come from one file.
- Accept when: CFG-1 and CFG-2 met for current settings; later tickets add theirs.

**AS-17 QUERY endpoint**

- Depends on: AS-07, AS-11, AS-15, AS-16
- Steps: decode, validate, call, translate and return errors.
- Expected: the mean is served.
- Accept when: ARC-1, ARC-3, ARC-4, API-5, DEP-2 met for this scope.

**AS-18 Example client and reference check**

- Depends on: AS-17
- Steps: client sends protobuf `QUERY`; compare with Python.
- Expected: a demonstrable slice.
- Accept when: differential tests pass in the build; the first benchmark baseline is committed (PERF-7).

### 16.3 Increment 2: remaining values

Outcome: every result, one calculator at a time. Each ticket adds its response field, unit and differential tests, and proof. The independent sources are compared later, in AS-40a.

**AS-19 Minimum, maximum and sorting**

- Depends on: AS-18
- Steps: add sorted values type, min, max.
- Expected: the value is returned, exact and proven.
- Accept when: ordering proven; CAL-1 and CAL-2 met.

**AS-20 Median**

- Depends on: AS-19
- Steps: add median.
- Expected: the value is returned, exact and proven.
- Accept when: matches definition; CAL-1 and CAL-2 met.

**AS-21 Percentiles**

- Depends on: AS-19
- Steps: add p01, p05, p95, p99, one calculator each.
- Expected: the value is returned, exact and proven.
- Accept when: interpolation proven; CAL-1 and CAL-2 met.

**AS-22 Mode**

- Depends on: AS-19
- Steps: add mode, including ties and none.
- Expected: the value is returned, exact and proven.
- Accept when: matches definition; CAL-1 and CAL-2 met.

**AS-23 Variance**

- Depends on: AS-18
- Steps: add sum of squares and variance.
- Expected: the value is returned, exact and proven.
- Accept when: exact, no rounding; CAL-1 and CAL-2 met.

**AS-24 Standard deviations**

- Depends on: AS-23
- Steps: add sd1 and sd2.
- Expected: the value is returned, exact and proven.
- Accept when: correct rounding of roots proven; CAL-1 and CAL-2 met.

**AS-25 Bands**

- Depends on: AS-24
- Steps: add the four bands.
- Expected: the value is returned, exact and proven.
- Accept when: computed from exact values; CAL-1 and CAL-2 met.

**AS-26 Correlation**

- Depends on: AS-23
- Steps: add correlation and `CONSTANT_SERIES`.
- Expected: the value is returned, exact and proven.
- Accept when: proof statement 3 met; CAL-1 and CAL-2 met.

**AS-27 Whole-result proofs**

- Depends on: AS-20, AS-21, AS-22, AS-25, AS-26
- Steps: add reordering and calculator equivalence across the result.
- Expected: the core is complete.
- Accept when: all proof statements check; CAL-1, CAL-2 and CAL-5 met.

### 16.4 Increment 3: security and limits

Outcome: safe to expose.

**AS-28 TLS**

- Depends on: AS-17
- Steps: add TLS, certificate paths and reload.
- Expected: encrypted calls only.
- Accept when: TLS-1 to TLS-3 met.

**AS-29 API keys**

- Depends on: AS-28
- Steps: key tool, key file, authentication.
- Expected: only known callers served.
- Accept when: KEY-1, KEY-2 met; 401 as documented.

**AS-30 Key rotation**

- Depends on: AS-29
- Steps: reload keys without restart.
- Expected: keys change safely.
- Accept when: KEY-3 met.

**AS-31 Timeouts and protocol**

- Depends on: AS-17
- Steps: HTTP versions, size limit and timeouts.
- Expected: slow or large requests refused.
- Accept when: LIM-1, LIM-2 timeouts and LIM-4 met.

**AS-32 Capacity**

- Depends on: AS-29
- Steps: worker pool, per-key limit, memory ceiling.
- Expected: overload refused cleanly.
- Accept when: OPS-2, PERF-4, LIM-3 and LIM-5 met.

**AS-32a Size lanes**

- Depends on: AS-32
- Steps: write the scheduler, its configuration and the reserved slots, with their tests.
- Expected: small requests are not held up by large ones.
- Accept when: LANE-1 to LANE-7, LANE-9, PERF-3, CFG-3, CFG-4 and LTS-1 to LTS-5 met.

### 16.5 Increment 4: operation

Outcome: repeatable requests are cheap and problems are visible.

**AS-33 Cache store**

- Depends on: AS-27, AS-29
- Steps: hash, store, expiry and isolation.
- Expected: repeats skip calculation.
- Accept when: IDM-1 to IDM-5, IDM-7 met.

**AS-34 Cache under load**

- Depends on: AS-33
- Steps: combine identical requests.
- Expected: no duplicate work.
- Accept when: IDM-6 met.

**AS-35 Logging**

- Depends on: AS-17
- Steps: structured UTC logs, UTF-8, rotation.
- Expected: readable, safe logs.
- Accept when: OPS-1, OBS-8, OBS-9, LOG-1 to LOG-7, log part of OPS-6 met.

**AS-36 Metrics**

- Depends on: AS-32a, AS-34
- Steps: expose metrics on the admin port.
- Expected: behaviour measurable.
- Accept when: OBS-1 to OBS-6, OBS-10 to OBS-12, IDM-8, LANE-8 and CFG-5 met.

**AS-37 Health and restart**

- Depends on: AS-36
- Steps: health checks, graceful shutdown, `launchd`.
- Expected: survives a crash.
- Accept when: OPS-3, OPS-4 met.

**AS-37a Local deployment**

- Depends on: AS-28, AS-37
- Steps: write the deploy, smoke test and remove commands; set the ports.
- Expected: every later test runs against a real local deployment.
- Accept when: PERF-5, PERF-6, LOC-1 to LOC-3 and SCR-1 to SCR-6 met for the smoke test; later test tickets follow the same rules.

**AS-38 Dashboard and alerts**

- Depends on: AS-36
- Steps: Grafana, alerts, retention.
- Expected: problems raise a notification.
- Accept when: OBX-1 to OBX-8, OBS-7, OPS-5, OPS-6, OUT-3 met; each alert triggered once.

### 16.6 Increment 5: release

Outcome: evidence that the service meets this spec.

**AS-39 Published contract**

- Depends on: AS-27, AS-32
- Steps: publish contract, Swagger UI and client guide.
- Expected: a new caller can use it.
- Accept when: API-6, OUT-4 met.

**AS-40 End-to-end scenarios**

- Depends on: AS-30, AS-34, AS-37a
- Steps: automate section 11.3.
- Expected: real calls pass.
- Accept when: E2E-01 to E2E-10 pass.

**AS-40a Independent validation**

- Depends on: AS-11a, AS-40
- Steps: mark Blocked and ask Jon to have the model written (`START.md` prompt 2); run the comparison of the release build's calculators, including the largest case and the weather data, and fix any difference; ask Jon to merge the `model` branch (IND-18); run the comparison again with fresh random data and a recorded seed; record the results.
- Expected: the calculations are confirmed by sources the builder did not write.
- Accept when: IND-1 to IND-18, DAT-6 and IMV-6 met.

**AS-40b Weather showcase**

- Depends on: AS-40a
- Steps: write the client script, run all 365 comparisons through the deployed service and produce the ranked report.
- Expected: Jon can see which dates had similar patterns, from real use of the service.
- Accept when: UC-1 to UC-5, WX-2, WX-5 to WX-7, DAT-4, DAT-5 and DAT-7 met.

**AS-41 Volume driver**

- Depends on: AS-40
- Steps: load driver with recorded figures.
- Expected: repeatable load.
- Accept when: VOL-01, VOL-02 run; RET-1 to RET-4 met.

**AS-42 Volume results**

- Depends on: AS-38, AS-41
- Steps: run the rest of section 11.4.
- Expected: measured capacity.
- Accept when: VOL-03 to VOL-10, OBS-13, PERF-1, PERF-2, LTS-6, OUT-2 met.

**AS-43 Security checks**

- Depends on: AS-40
- Steps: automate SEC-01 to SEC-06.
- Expected: controls verified.
- Accept when: all pass.

**AS-44 Fuzzing and review**

- Depends on: AS-43
- Steps: run SEC-07 to SEC-09.
- Expected: no known serious weakness.
- Accept when: findings report committed.

**AS-45 Full gate and rollback**

- Depends on: AS-40b, AS-42, AS-44
- Steps: build the single gate command and its GitHub check, rehearse rollback, write the runbook.
- Expected: one local command proves the whole product.
- Accept when: DOD-4, IND-19, PERF-7, PERF-8 and LOC-4 to LOC-8 met; the check is shown to block a missing, failed and out-of-date record.

**AS-46 Open source readiness**

- Depends on: AS-45
- Steps: licences and project documents; complete the README and test it with a fresh session.
- Expected: safe to publish.
- Accept when: OSS-1 to OSS-7, UC-6, RDM-2, RDM-3, RDM-5 and RDM-6 met.

**AS-47 Sign-off and pull request**

- Depends on: AS-39, AS-40b, AS-46
- Steps: complete `TRACE.md` and `REPORT.md`, run the full gate and `verify-release.sh` on the final commit, raise the pull request, run Claude's review, fix findings and rerun the gate if files changed, then tag after the merge.
- Expected: one pull request with all the evidence.
- Accept when: DOD-1 to DOD-6, TRK-7, TRK-8, DOD-7, GRD-3 to GRD-14, OWN-1 to OWN-5, PRC-1 to PRC-10, ACP-1 to ACP-3, MUT-4, MUT-5, REV-4, AGT-8, BLD-4, OUT-1 met.

### 16.7 Increment 6: MCP adapter (phase 2)

Outcome: analyse files through MCP.

**AS-48 Read allowed files**

- Depends on: AS-47
- Steps: read columns and check scales.
- Expected: safe, exact input.
- Accept when: MCP-3, MCP-4 met.

**AS-49 MCP tool**

- Depends on: AS-48
- Steps: expose the tool and call the service.
- Expected: unchanged results.
- Accept when: MCP-1, MCP-2, MCP-5, MCP-6 met.
