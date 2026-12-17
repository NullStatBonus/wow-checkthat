## ADDED Requirements

### Requirement: Model controls, table utilities and group interactions

The level 9 runner SHALL preserve supported camera inputs, table ordering rules, bag slot state and explicit group replies on each client.

#### Scenario: Unmeasured native camera operation

- **WHEN** an addon applies a supplied camera record without a native transform model
- **THEN** the control receives the record and the transform remains a reported default

#### Scenario: Priority queue replacement

- **WHEN** an addon changes the priority of an existing associative entry
- **THEN** the queue reorders it without creating a second entry and retains insertion order for equal priorities

#### Scenario: Group confirmation

- **WHEN** a player accepts a party conversion dialog
- **THEN** the fixture receives the corresponding group action

#### Scenario: Visible bag refresh

- **WHEN** a displayed bag slot changes and the addon requests a refresh
- **THEN** the matching button reflects the new slot state

#### Scenario: Addon calls a widget action with no simulated effect

- **WHEN** the addon uses a widget method that only records its arguments
- **THEN** the report lists its name under typed defaults without its arguments and the run cannot earn HIGH confidence
- **AND** a call from test setup alone does not lower addon confidence
