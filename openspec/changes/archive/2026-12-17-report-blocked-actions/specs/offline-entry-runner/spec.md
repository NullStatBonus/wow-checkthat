## ADDED Requirements

### Requirement: Blocked actions in verified addon tests
Level 9 forced verification SHALL reject recorded blocked actions even when the client did not raise a Lua error.

#### Scenario: Blocked edit followed by reload
- **WHEN** an addon attempts a blocked macro edit during combat and the test reloads
- **THEN** forced verification fails with the blocked action name

#### Scenario: Ordinary test result
- **WHEN** a passing addon test leaves a blocked action or retained table violation
- **THEN** the ordinary report preserves its result, identifies the test in a warning and sets client confidence to LOW
