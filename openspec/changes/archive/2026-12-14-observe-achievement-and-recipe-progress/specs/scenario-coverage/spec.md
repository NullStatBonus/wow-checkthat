## ADDED Requirements

### Requirement: Achievement and recipe progress callbacks
The event probe SHALL observe achievement and recipe callbacks from successive level 9 snapshots.

#### Scenario: Progress on a tracked personal achievement
- **WHEN** a tracked criterion completes with a description
- **THEN** listeners receive a progress refresh, the tracked IDs and the client-specific criterion payload

#### Scenario: Learn a personal recipe
- **WHEN** the same personal recipe changes from explicitly unlearned to learned
- **THEN** listeners receive its recipe ID once
