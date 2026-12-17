## ADDED Requirements

### Requirement: Idle widget readings with context
Level 9 SHALL scope raised level and secret prevention readings to supported idle widgets and report defaults outside those contexts.

#### Scenario: Change frame order
- **WHEN** a fresh anonymous Frame is raised and its raised level is queried
- **THEN** the query reports default use

### Requirement: Dedicated mana changes
Level 9 SHALL deliver UNIT_MANA with the unit token on a change between two numeric mana readings for the same unit.

#### Scenario: Secondary mana changes
- **WHEN** energy stays the primary resource and the unit loses secondary mana
- **THEN** the listener can read the new mana during the callback
