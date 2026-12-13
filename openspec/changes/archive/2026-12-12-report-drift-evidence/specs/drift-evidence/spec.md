## ADDED Requirements

### Requirement: Compare predictions against attributable runs
The drift command SHALL match plan and test client aliases and attribute stale counts only to the corresponding client.

#### Scenario: Mixed predictions
- **WHEN** a plan predicts pass for era and a test predicts failure for classic-era on the same step
- **THEN** the combined prediction is failure and is compared once for that run

#### Scenario: Older addon
- **WHEN** only Era has a stale run
- **THEN** Forever reports zero stale runs

### Requirement: Verify complete evidence on request
The command SHALL offer an opt-in gate requiring agreement on every prediction with required outcomes for the specified addon version, compiled plan and client census build.

#### Scenario: Partial result
- **WHEN** a pass prediction meets only a partial result
- **THEN** the legacy score counts agreement and the evidence gate fails

#### Scenario: Missing or stale evidence
- **WHEN** a client lacks a current comparison for any predicted step
- **THEN** the gate fails and reports the gap
