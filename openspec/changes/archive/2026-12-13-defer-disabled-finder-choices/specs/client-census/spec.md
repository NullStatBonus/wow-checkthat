## ADDED Requirements

### Requirement: Finder coverage gates
Coverage planning SHALL apply build-matched dungeon and raid availability separately to exclusive choice queries while retaining shared calls.

#### Scenario: Only raid finder is unavailable
- **WHEN** the matching build records dungeon finder enabled and raid finder disabled
- **THEN** only the raid choice order is deferred among finder choices
- **AND** shared lock, role and scenario queries stay active

#### Scenario: Stale capture
- **WHEN** the capture build differs from the inventory
- **THEN** both choice lists remain active
