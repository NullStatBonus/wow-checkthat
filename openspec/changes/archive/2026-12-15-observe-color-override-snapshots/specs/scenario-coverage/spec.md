## ADDED Requirements

### Requirement: Observe color override delivery on each build
Event coverage SHALL observe both color events on each build.

#### Scenario: No Era setter
- **WHEN** the probe supplies and resets an Era color override
- **THEN** a listener receives the update and reset without a simulated Era setter
