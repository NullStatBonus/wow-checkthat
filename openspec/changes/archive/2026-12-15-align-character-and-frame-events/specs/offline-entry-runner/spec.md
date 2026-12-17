## ADDED Requirements

### Requirement: Level 9 character and frame isolation
The simulator SHALL distinguish pet spellbook slots, frame depth and actual state transitions on both clients.

#### Scenario: Pet spellbook lookup
- **WHEN** only a player spell or pet action exists at a pet book index
- **THEN** the pet book lookup returns nil

#### Scenario: Frame hierarchy
- **WHEN** a frame queries its highest level
- **THEN** include itself and direct children, adding deeper descendants when requested

#### Scenario: Challenge activity
- **WHEN** an active challenge map appears or changes
- **THEN** emit a start with that map ID, skipping flag-only changes and clears

#### Scenario: Equipment changes
- **WHEN** a snapshot or cursor transfer changes an equipment slot
- **THEN** report the changed slot with its resulting empty flag
