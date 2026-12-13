# seeded-regressions Specification

## Purpose
Measure which controlled addon defects the offline runner detects.

## Requirements

### Requirement: Attribute each defect to the expected check
The runner SHALL require passing controls and a specific assertion failure for each defect on each client.
#### Scenario: Wrong diagnostic
- **WHEN** the mutant crashes or another check fails
- **THEN** the report fails and does not count detection
#### Scenario: Repeatability
- **WHEN** worker count changes
- **THEN** case verdicts remain identical

### Requirement: Keep executions explicit
The runner SHALL isolate seeded edits and report gaps and skipped comparisons.
#### Scenario: No local inputs
- **WHEN** no optional source or trusted addon is specified
- **THEN** the corpus runs offline using repository fixtures and reports skipped source comparisons

#### Scenario: Interaction totals
- **WHEN** a test uses the pointer, keyboard, wheel or drag helpers
- **THEN** each requested input contributes once, including across reload, and an automatic leave during hover adds no extra input

### Requirement: Bound parallel seeded runs
The verifier SHALL isolate each seeded edit in its own copy, bound the total number of simultaneous client processes by the worker limit, and assign results to the requested client in a stable order.

#### Scenario: Overlapping mutations
- **WHEN** three workers execute cases on both clients
- **THEN** each process sees only the intended fault and the output retains the serial case order

#### Scenario: Misdirected result
- **WHEN** the expected failure is reported for a different client
- **THEN** the intended client has no detection for that case

### Requirement: Detect missing and stale background reports
The seeded suite SHALL pair working and defective addon callbacks on both clients. Each control SHALL require the expected event sequence and evidence before a defect can earn detection credit.

#### Scenario: Hidden view
- **WHEN** an injected bag update schedules a delayed report while the view is hidden
- **THEN** the control records nothing early and reports once the timer fires
- **AND** suppressing the callback for a hidden view fails the expected check

#### Scenario: Replaced run
- **WHEN** a run is replaced with the same ID before an earlier timer fires
- **THEN** the old callback records nothing and a new bag update reports successfully
- **AND** a guard that checks only the ID fails the stale report check

#### Scenario: Resumed run
- **WHEN** an addon loads before a run starts and loads again after a simulated reload
- **THEN** the control reports the restored value only in the resumed run
- **AND** omitting the restored fact fails its named assertion
