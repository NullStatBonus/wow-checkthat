## ADDED Requirements

### Requirement: Keep diagnostics distinct from evidence
The addon SHALL preserve legacy text matching and numeric event times while displaying bounded, timestamped local diagnostics. It SHALL NOT change saved test results when a player clears diagnostics.

#### Scenario: Copy a report
- **WHEN** the player views read-only results or diagnostics while new events arrive
- **THEN** the selected snapshot stays unchanged and can be closed without losing the open question

#### Scenario: Validate a pasted plan
- **WHEN** the player submits an invalid string
- **THEN** the editable import remains recoverable and the selected plan stays unchanged

#### Scenario: Review prior evidence
- **WHEN** a plan uses an existing exact or anchored log check
- **THEN** the same text and clock semantics apply to prior and newly observed events and missing evidence remains unverified
