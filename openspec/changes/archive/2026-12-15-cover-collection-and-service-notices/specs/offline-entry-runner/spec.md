## ADDED Requirements

### Requirement: Collection and service notifications
Level 9 SHALL distinguish explicit service replies from changes to existing collection and pet battle records.

#### Scenario: Power metadata
- **WHEN** a Forever power record changes without an explicit learned ID
- **THEN** the listener receives a metadata refresh without a learned power announcement

#### Scenario: Pet battle health
- **WHEN** a Forever pet loses health between two battle snapshots
- **THEN** the callback supplies the signed change and the query returns the new health

#### Scenario: Token result
- **WHEN** a fixture supplies a redemption response
- **THEN** the listener receives the result and choice in that order without a transaction

#### Scenario: Repeated social error
- **WHEN** consecutive snapshots contain the same club error with clubs enabled
- **THEN** the repeated snapshot does not emit another error
