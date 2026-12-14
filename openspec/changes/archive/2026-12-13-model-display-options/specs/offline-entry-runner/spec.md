## ADDED Requirements

### Requirement: Simulated display options

Level 9 SHALL keep automatic UI scale, screen density and monitor settings independent on both clients.

#### Scenario: Manual UI scale

- **WHEN** an addon uses the stock default scale helper with a manual UI scale active
- **THEN** the helper applies its bounds to the automatic scale derived from physical height

#### Scenario: Primary display selector

- **WHEN** a test supplies named monitors and marks the second display primary
- **THEN** the menu includes the automatic selector and both displays and monitor ID 0 uses the primary modes unless an explicit ID 0 fixture exists

#### Scenario: Display capabilities

- **WHEN** video state supplies a density multiplier and outline capability
- **THEN** the global queries reflect those values and replacing video state removes the old values
