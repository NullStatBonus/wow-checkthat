## ADDED Requirements

### Requirement: Color override snapshots
Level 9 SHALL compare complete maps of ColorOverride keys to RGB triples on both clients.

#### Scenario: Replace a map
- **WHEN** added, changed or removed keys differ from the previous map
- **THEN** each changed key produces one COLOR_OVERRIDE_UPDATED in numeric order

#### Scenario: Reset all colors
- **WHEN** a nonempty map is replaced with false
- **THEN** one COLOR_OVERRIDES_RESET fires without arguments

#### Scenario: Invalid map
- **WHEN** a key or RGB triple is invalid
- **THEN** the previous state remains intact and no change is published
