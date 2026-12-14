## ADDED Requirements

### Requirement: Quest tracker and dialog fixture state

The level 9 client SHALL supply supported quest, scenario and conversation queries from current fixtures.

#### Scenario: Track tasks on Forever

- **WHEN** the map changes or a timed task expires
- **THEN** subsequent queries reflect current map membership and exclude expired tasks from the list

#### Scenario: Read quest presentation on Forever

- **WHEN** a quest has widget sets and an offer is selected
- **THEN** the widget lookup uses quest ID and set type and the dialog origin follows the current offer

#### Scenario: Inspect scenario presentation

- **WHEN** a caller modifies returned theme colors or Forever map icons
- **THEN** the next query retains the configured values

#### Scenario: Hide a timed choice on Forever

- **WHEN** the choice UI hides during a pending response or active countdown
- **THEN** the choice remains available and the countdown follows virtual time

#### Scenario: Ignore a conversation on Forever

- **WHEN** the current talking head is ignored
- **THEN** the line and its animation stay hidden after deferral ends until a new line arrives
