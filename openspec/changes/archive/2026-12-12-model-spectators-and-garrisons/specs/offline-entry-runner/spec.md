## ADDED Requirements

### Requirement: Spectator, garrison and popup state

The level 9 runner SHALL resolve spectator queries from the selected match, keep garrison assignments consistent and isolate optional unit popup source from existing models.

#### Scenario: Match changes
- **WHEN** a fixture selects a different match
- **THEN** player lookups use that match's roster

#### Scenario: Reserved follower
- **WHEN** a follower is assigned to a mission
- **THEN** an incompatible building assignment is rejected

#### Scenario: Unit popup extension without a base
- **WHEN** a client popup file tries to extend a missing shared definition at load time
- **THEN** the existing census table remains unchanged
