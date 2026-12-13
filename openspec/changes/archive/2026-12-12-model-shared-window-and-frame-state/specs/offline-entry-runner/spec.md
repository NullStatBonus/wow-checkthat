## ADDED Requirements

### Requirement: Shared window state at level 9

The level 9 runner SHALL reflect fixture time, account state and unit settings in supported UI controls and SHALL exclude empty extension hooks from substantive call counts.

#### Scenario: Synchronized flashes

- **WHEN** two frames join one flash group at different times
- **THEN** their phase agrees and each frame retains its own expiry

#### Scenario: Chat suggestions

- **WHEN** the player presses Escape with suggestions open
- **THEN** the suggestions close and the draft remains

#### Scenario: Nameplate settings

- **WHEN** a packed flag changes for a bound plate
- **THEN** the plate uses the new setting and adjacent flags remain intact

#### Scenario: Client windows

- **WHEN** an Era player selects a pet book without pet spells
- **THEN** the current book remains selected

#### Scenario: Tracker startup

- **WHEN** Forever receives world and variable readiness events
- **THEN** the tracker initializes without guessing missing module callbacks
