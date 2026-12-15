## ADDED Requirements

### Requirement: Item-scoped Runeforge queries and request isolation
Level 9 SHALL distinguish Runeforge items by location, preserve modifier order and keep item requests separate from inventory mutations.

#### Scenario: Equal item IDs in different slots
- **WHEN** only one slot has a matching power list
- **THEN** only that slot returns the supplied powers

### Requirement: Visible War Game rows and session snapshots
Level 9 SHALL use visible indices for War Game queries and require explicit kiosk opt-in for session state.

#### Scenario: Collapse an earlier section
- **WHEN** a section above the selected map collapses
- **THEN** the visible selection index changes and still identifies the same map

#### Scenario: Kiosk disabled
- **WHEN** a session is present without the account opt-in
- **THEN** the session cannot enable kiosk behavior
