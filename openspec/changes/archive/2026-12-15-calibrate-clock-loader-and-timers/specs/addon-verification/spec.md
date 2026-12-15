## ADDED Requirements

### Requirement: Clock and companion addon calibration
Candidate verification SHALL replay H1, H2, H7, M1, I16, I18 and W1 against the matching client builds. The replay SHALL load the companion addon files and compare recorded alpha steps, calendar fields, pet counts and timer responses.

#### Scenario: Realm month change
- **WHEN** the virtual realm clock crosses midnight on the last day of the month with no selected calendar month
- **THEN** the current calendar month and game clock advance together

#### Scenario: Breath timer in progress
- **WHEN** a timer supplies separate start event, initial and progress values
- **THEN** the start callback can read the initial slot and current progress without changing its event arguments
