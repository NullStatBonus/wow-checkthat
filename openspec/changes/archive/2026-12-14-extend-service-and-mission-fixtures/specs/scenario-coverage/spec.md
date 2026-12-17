## ADDED Requirements

### Requirement: World and mission event evidence
The Forever event exercise SHALL record addon callbacks for day transitions, weather changes, mission board activity and shipment updates.

#### Scenario: New mission arrives
- **WHEN** a new available random mission appears in an existing mission list
- **THEN** the listener receives its follower type and mission ID and can read the new list

#### Scenario: Several shipments arrive
- **WHEN** the received count increases by several shipments in one snapshot
- **THEN** the listener receives one receipt notification
