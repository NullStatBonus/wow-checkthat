## ADDED Requirements

### Requirement: Level 9 login and world updates
Level 9 SHALL deliver binding readiness per UI load and render readiness after the first positive frame unless explicitly delivered. It SHALL derive timer, pet, trainer and world notifications from the applicable client state.

#### Scenario: First frame
- **WHEN** a hook drains zero-delay timers and then advances two frames
- **THEN** the addon receives one render notification after the first frame's update

#### Scenario: Pet replacement
- **WHEN** the player changes pets before a delayed dismissal completes
- **THEN** the replacement pet remains active

#### Scenario: Timer removal
- **WHEN** a world timer disappears from the supplied state
- **THEN** the stop listener receives its ID and can no longer query the old timer
