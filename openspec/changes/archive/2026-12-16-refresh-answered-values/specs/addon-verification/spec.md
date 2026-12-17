## ADDED Requirements

### Requirement: Refresh previously answered Forever templates
The development probe SHALL restrict a targeted refresh to current built-in jobs previously answered on the same client line. It SHALL preserve functions already saved on this build and pause in combat.

#### Scenario: A historical function is absent from the current list
- **WHEN** the tester refreshes values
- **THEN** the probe omits the function and never invokes arguments supplied by a save

#### Scenario: A tester chooses one batch
- **WHEN** the tester runs the next batch command
- **THEN** the probe records at most 60 functions and waits for another command
