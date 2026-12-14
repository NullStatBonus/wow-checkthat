## ADDED Requirements

### Requirement: Observe unit and dialog changes
The event fixture SHALL exercise soft targets, distance, level cap, gossip prompts and COD amounts on both clients.

#### Scenario: Explicit transitions
- **WHEN** a prompt appears and is withdrawn while gossip stays open
- **THEN** the fixture observes confirmation and cancellation separately

#### Scenario: Distance boundary
- **WHEN** a tracked unit moves from 249 to 250 yards
- **THEN** the distance update reports the unit outside the threshold
