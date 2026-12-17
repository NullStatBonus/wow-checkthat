## ADDED Requirements

### Requirement: Widget and interaction query state

Level 9 SHALL read supported widget, group, chat and spell queries from active state.

#### Scenario: Cooldown units

- **WHEN** an addon sets a cooldown in seconds
- **THEN** the cooldown time query returns the start and duration in milliseconds

#### Scenario: Event registration changes

- **WHEN** a frame removes an explicit registration
- **THEN** the explicit registration query no longer lists that frame for the event
