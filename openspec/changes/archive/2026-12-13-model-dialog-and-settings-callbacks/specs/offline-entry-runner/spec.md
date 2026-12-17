## ADDED Requirements

### Requirement: Stock dialog and settings callbacks update offline state

The level 9 harness SHALL preserve confirmation, edit, registration and filter behavior for supported controls on Classic Era and Forever.

#### Scenario: Edit a member note

- **WHEN** a user submits the selected member's note and then cancels a second edit
- **THEN** the club retains the first value and the hidden editor clears its text

#### Scenario: Reuse a friend dialog

- **WHEN** a Battle.net note follows a character note
- **THEN** each submission addresses only the corresponding account or character

#### Scenario: Delay party decline

- **WHEN** the invitation appears
- **THEN** the decline button becomes available after half a second on the virtual clock

#### Scenario: Register settings

- **WHEN** a callback registers before both in-game readiness events
- **THEN** the callback waits for both events before running

#### Scenario: Select a combat log filter

- **WHEN** a quick button selects an event filter
- **THEN** the active filter reflects the selected sources and destinations
