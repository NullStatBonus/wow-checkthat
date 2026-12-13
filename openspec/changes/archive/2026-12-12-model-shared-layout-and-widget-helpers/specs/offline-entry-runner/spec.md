## ADDED Requirements

### Requirement: Level 9 shared UI state
Level 9 SHALL model grid placement, magnetism, status changes and reusable control state against the selected client.

#### Scenario: Button disabled during a press
- **WHEN** a button with displaced regions is disabled during a press
- **THEN** its original anchor offsets return and the pressed state clears

#### Scenario: External popup closure
- **WHEN** an attached flyout is hidden outside its owner
- **THEN** the owner clears the open state and updates the arrow

#### Scenario: Status values
- **WHEN** a nonsecret status value changes and the same value is set again
- **THEN** the value change handler receives the changed value only once

### Requirement: Level 9 client windows
The runner SHALL use current fixture state for quest, bonus roll, unit and travel UI behavior without attributing fixture setup to addon actions.

#### Scenario: Reward controls
- **WHEN** a quest reward panel initializes and requests the same reward slot twice
- **THEN** the slot retains its button identity without creating guessed child frames for the button list

#### Scenario: Route change
- **WHEN** a player hovers a direct flight after inspecting a connecting flight
- **THEN** unused routes and distant stops are hidden
