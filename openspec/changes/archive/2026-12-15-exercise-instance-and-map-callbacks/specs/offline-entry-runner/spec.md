## ADDED Requirements

### Requirement: Instance and service listener payloads

Level 9 SHALL deliver build-specific instance welcomes and documented preference, map, journal, market, dye and Azerite callbacks from the matching fixture transitions or explicit responses.

#### Scenario: Raid entry after loading

- **WHEN** a named raid with reset data finishes loading
- **THEN** Era listeners receive split time and a lock flag and Forever listeners receive seconds and both flags

#### Scenario: Market response

- **WHEN** a black market snapshot supplies a winning bid notice
- **THEN** listeners receive the market and item IDs with the updated snapshot available
