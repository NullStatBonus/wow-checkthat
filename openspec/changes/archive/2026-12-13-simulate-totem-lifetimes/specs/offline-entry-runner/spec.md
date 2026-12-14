## ADDED Requirements

### Requirement: Level 9 totem lifetimes

The simulator SHALL use the active totem record for remaining time, dismissal and offline targeting.

#### Scenario: Timed restricted totem

- **WHEN** a positive duration expires on a totem that cannot be dismissed
- **THEN** the timer removes the totem and publishes one slot update even though manual dismissal did nothing

#### Scenario: Replaced slot

- **WHEN** the old timer fires after slot replacement
- **THEN** it leaves the new totem, target and remaining duration unchanged

#### Scenario: Removal of the active target

- **WHEN** a targeted totem is dismissed
- **THEN** the simulated target clears and the slot capacity and multicast choices remain available
