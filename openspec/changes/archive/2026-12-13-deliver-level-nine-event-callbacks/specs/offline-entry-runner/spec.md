## ADDED Requirements

### Requirement: Level 9 callback event delivery

The level 9 runner SHALL dispatch registered global and frame event callbacks under the script budget, respect unit filters and removal, and credit direct addon callbacks only after successful delivery.

#### Scenario: Stock global callback is removed

- **WHEN** a stock Event.RegisterCallback handle is unregistered
- **THEN** later deliveries skip that callback

#### Scenario: Unit mismatch

- **WHEN** a player-only callback receives a target event
- **THEN** the runner skips that callback and credits no delivery for it
