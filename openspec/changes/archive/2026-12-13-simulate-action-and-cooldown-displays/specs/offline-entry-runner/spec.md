## ADDED Requirements

### Requirement: Level 9 action and status displays

Level 9 SHALL update packaged action and status display state on each supported client and preserve client-specific overrides.

#### Scenario: A button changes action page

- **WHEN** the selected slot changes to an empty action
- **THEN** the button drops its stale icon and tracks the new slot

#### Scenario: A widget bar is reused

- **WHEN** a status bar receives a replacement range and value
- **THEN** the bar uses the new limits and updates its label

#### Scenario: Animated progress crosses a level

- **WHEN** the bar advances through a level boundary
- **THEN** it completes the prior range and advances in the new range

#### Scenario: A Forever cooldown item is rebound

- **WHEN** a forced refresh uses the current cooldown ID
- **THEN** the item refreshes spell selection and invalidates the cached alert types
