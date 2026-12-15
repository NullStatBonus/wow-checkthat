## ADDED Requirements

### Requirement: Caller-specific secret access and value checks
Level 9 SHALL keep a function's relinquished secret access separate from its simulated security status and reject secure value claims for insecure callers.

#### Scenario: Sibling closures
- **WHEN** a simulated stock function drops access
- **THEN** its access query returns false and a different function keeps its prior permissions

#### Scenario: Unknown value provenance
- **WHEN** a simulated secure caller asks about the taint of a value
- **THEN** the caller gets no invented decision or owner and the default path records the call

### Requirement: Explicit spectator and housing data
Level 9 SHALL answer explicit spectator flags on both clients and deliver housing acquisition notices only for enabled housing snapshots.

#### Scenario: One-shot notice
- **WHEN** an enabled snapshot supplies a valid toast type and name without an icon
- **THEN** the callback retains the empty icon slot and the snapshot does not retain the notice
