## ADDED Requirements

### Requirement: Era shared engine notifications
Level 9 SHALL distinguish supplied Era proposal outcomes and expose committed specialization and trait changes to listeners.

#### Scenario: Proposal replaced by an explicit result
- **WHEN** a pending proposal ends with a supplied success or failure
- **THEN** the matching result fires once and finder availability stays unchanged

#### Scenario: Era specialization selection
- **WHEN** the selected index changes between distinct unlocked tabs in one active group
- **THEN** the callback supplies the player token and can query the new selection

#### Scenario: Consecutive trait maps
- **WHEN** tree and entry records change or disappear between two explicit Era maps
- **THEN** listeners receive affected IDs in sorted order per map and a repeated snapshot stays silent
