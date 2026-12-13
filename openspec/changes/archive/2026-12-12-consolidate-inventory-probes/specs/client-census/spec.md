## ADDED Requirements

### Requirement: Consolidated read-only evidence

The development probe SHALL collect a fixed set of queries on request without executing user-supplied names. The probe SHALL keep a completed snapshot per build separate from the client census.

#### Scenario: Combat or cancellation
- **WHEN** the character enters combat during a scan
- **THEN** the scan pauses and cancellation retains prior completed results

#### Scenario: A call fails
- **WHEN** one query fails or returns a private value
- **THEN** the scan continues without storing private text or error messages
