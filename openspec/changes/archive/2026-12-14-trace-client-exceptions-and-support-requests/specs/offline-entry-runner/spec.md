## ADDED Requirements

### Requirement: Bounded client exception metadata
Level 9 SHALL keep at most 50 frame counts in the opt-in exception trace and exclude diagnostic text.

#### Scenario: A map pin reports an error
- **WHEN** the Forever pin reports an invalid map with tracing active
- **THEN** the trace records one skipped frame without retaining the message

### Requirement: Isolated support requests and debug pin reads
Both clients SHALL keep ticket request traces separate from service state and restrict debug pin snapshots to the supplied GM role.

#### Scenario: A ticket deletion is requested
- **WHEN** a test invokes the legacy ticket deletion call
- **THEN** the trace records its name and the supplied ticket remains unchanged

#### Scenario: An ordinary player reads debug pins
- **WHEN** the fixture contains debug objects without a GM client role
- **THEN** no debug object data is returned
