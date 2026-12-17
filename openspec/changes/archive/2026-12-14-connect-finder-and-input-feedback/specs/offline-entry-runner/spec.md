## ADDED Requirements
### Requirement: Gamepad and loot state
The harness SHALL share input settings, temporary overrides and loot records with their level 9 queries.

#### Scenario: Release a temporary setting
- **WHEN** a Forever addon removes a temporary CVar
- **THEN** the underlying saved value is visible and unrelated overrides remain

#### Scenario: Read loot after taking an item
- **WHEN** a slot is looted
- **THEN** subsequent loot snapshots preserve the indices of remaining slots

#### Scenario: Request automatic loot
- **WHEN** a Forever addon requests the automatic loot toggle
- **THEN** the next loot window reports that preference and consumes it
