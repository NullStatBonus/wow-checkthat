## ADDED Requirements

### Requirement: Programmatic button callbacks
Offline level 9 SHALL dispatch PreClick, OnClick and PostClick in order on Era and Forever.

#### Scenario: Default left click
- **WHEN** a test calls Button:Click() with all three scripts installed
- **THEN** each runs once in the recorded order with LeftButton

#### Scenario: Legacy button
- **WHEN** a level 8 test makes the same call
- **THEN** only OnClick runs
