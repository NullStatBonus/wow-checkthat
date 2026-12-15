## ADDED Requirements

### Requirement: Archived widget transitions
Level 9 SHALL replay the full W23 setter sequence for archived widget samples and compare supported getter results before and after each call and its error outcome.

#### Scenario: Value before the first range
- **WHEN** the archived sequence sets a fresh slider value to 0.5 before setting a range
- **THEN** its value remains zero

#### Scenario: Focused widget sample
- **WHEN** W23 contains only the focused getter readings
- **THEN** verification checks getters without granting setter evidence
