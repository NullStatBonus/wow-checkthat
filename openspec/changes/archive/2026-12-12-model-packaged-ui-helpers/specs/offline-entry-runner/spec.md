## ADDED Requirements

### Requirement: Packaged UI helper behavior
Level 9 SHALL model chat subscriptions, quest selection, button state and common numeric and texture helpers without an external UI checkout.

#### Scenario: A chat window closes
- **WHEN** an addon closes a docked window
- **THEN** the window leaves the dock and its subscriptions clear

#### Scenario: Quest selection changes
- **WHEN** an addon closes Forever quest details
- **THEN** the log retains the selection

#### Scenario: A modified button has a unit
- **WHEN** an addon queries its modified unit
- **THEN** the fixture resolves attributes without performing an action

#### Scenario: An addon rounds a negative half
- **WHEN** an addon rounds -1.25 to one decimal place
- **THEN** both clients return -1.3
