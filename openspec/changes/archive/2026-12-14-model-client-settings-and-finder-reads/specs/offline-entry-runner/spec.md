## ADDED Requirements

### Requirement: Test setting reset and lobby snapshots
Level 9 SHALL isolate explicitly marked test settings and keep Forever lobby status independent of queue access.

#### Scenario: Reset a changed test setting
- **WHEN** a hook marks one of two changed settings and calls ResetTestCVars
- **THEN** only the marked setting returns to its registered default

#### Scenario: Display queue state
- **WHEN** a hook supplies a Forever lobby snapshot
- **THEN** status reads reflect it without enabling matchmaking

### Requirement: Explicit premade listing expiration
Level 9 SHALL deliver the supplied expiration cause only when an active listing disappears.

#### Scenario: A listing times out
- **WHEN** a fixture replaces a listing with a timeout
- **THEN** listeners receive the timeout event once and see no active listing
