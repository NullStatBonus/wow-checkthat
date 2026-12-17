## ADDED Requirements

### Requirement: Comparable release observations
The RowCheck candidate verifier SHALL require comparable calibration observations and matching standalone and pinned scenario outcomes before it emits a live claim.

#### Scenario: Source comparison fails
- **WHEN** the live comparison succeeds but an independent pinned offline run fails or lacks a matching client, plan or control
- **THEN** emit no public claim and keep private evidence out of the pinned command

#### Scenario: Missing calibration observations
- **WHEN** a frame parent capture lacks the required client relationships or no usable value template comes from the declared build
- **THEN** withhold calibration credit for that client

#### Scenario: Both comparisons pass
- **WHEN** both clients pass the independent comparisons against the same candidate
- **THEN** report the pinned commits, provider counts and defect counts separately from the live evidence summary
