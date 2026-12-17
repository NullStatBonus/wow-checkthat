## ADDED Requirements

### Requirement: Classic player report dialog
With matching Era source, level 9 SHALL use Blizzard's player report mixin on the hidden report frame.

#### Scenario: Location becomes invalid
- **WHEN** the player confirms a report after the location becomes invalid
- **THEN** the offline report call receives a nil location and the entered comment and the dialog closes

#### Scenario: Cancel report
- **WHEN** the player cancels
- **THEN** the dialog closes without a report call
