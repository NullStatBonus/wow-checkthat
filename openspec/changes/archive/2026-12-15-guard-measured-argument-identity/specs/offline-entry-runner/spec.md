## ADDED Requirements

### Requirement: Preserve measured argument identity
The runner SHALL count a lossy template collision or ignored extra argument as nearest while preserving the legacy answer and source build.

#### Scenario: A comma joins the unit and power type
- **WHEN** an addon supplies the string player,1 instead of the token player and the number 1
- **THEN** the measurement gate rejects the approximate match on both clients

#### Scenario: The reset calculation ignores extra arguments
- **WHEN** the addon passes an extra argument to the measured daily reset query
- **THEN** its answer counts as nearest instead of derived
