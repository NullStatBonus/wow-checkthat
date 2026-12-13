## ADDED Requirements

### Requirement: Addon preferences and shared control state

Level 9 SHALL resolve installed addons by name or index and preserve supported selection state in the addon list, search, speech and item controls.

#### Scenario: A dependency is shared

- **WHEN** an addon requires two addons with a common prerequisite
- **THEN** AddOnUtil loads that prerequisite once before its dependents

#### Scenario: Restore after a failed load

- **WHEN** a caller requests enablement restoration and loading fails
- **THEN** the previous enablement is restored and the failure reason is returned

#### Scenario: Undo a selection

- **WHEN** a player reverses the only pending enablement change
- **THEN** the addon list no longer requests a reload
