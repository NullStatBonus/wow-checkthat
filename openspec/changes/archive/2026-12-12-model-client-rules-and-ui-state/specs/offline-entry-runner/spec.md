## ADDED Requirements

### Requirement: Client settings and UI state

The level 9 runner SHALL read game rules, gamepad configurations, trait edits, UI widgets and communication data from the corresponding client fixtures.

#### Scenario: Decimal rule values
- **WHEN** a fixture sets a game rule to 75 and requests two decimal places
- **THEN** the numeric query returns 0.75

#### Scenario: Pending changes
- **WHEN** a gamepad configuration or trait purchase is staged
- **THEN** active state remains separate until application or commit

#### Scenario: Scoped records
- **WHEN** a test queries a widget visualization or a game account
- **THEN** the answer uses the matching type and identifier
