## ADDED Requirements

### Requirement: Reconcile finished and open evidence
The strict evidence gate SHALL require a finished matching run per prediction and reject conflicting current attempts or unreadable newer revisions.

#### Scenario: Open pass
- **WHEN** the only match belongs to an open run
- **THEN** report open-matched and a missing finished comparison

#### Scenario: Conflicting open result
- **WHEN** a finished pass and a current open partial exist for the same step
- **THEN** the evidence is incomplete

#### Scenario: Damaged revision
- **WHEN** a newer revision cannot be read
- **THEN** the evidence gate fails even if the older revision passed
