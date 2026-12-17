## ADDED Requirements

### Requirement: Focused Forever character readiness
On Forever 71346 and 71427 both readiness reports SHALL group missing step 12 readings by focused command. Current U1 stats, S3 specializations and S4 tree IDs SHALL count as collected on the main character.

#### Scenario: Main and starter profiles coexist
- **WHEN** the main character supplies U1, S3 and S4 and a level 1 character supplies the remaining step 12 readings on the same build
- **THEN** neither report requests a fresh character

#### Scenario: Main character only
- **WHEN** a main character above level 1 supplies all step 12 observations
- **THEN** only starter and binding commands remain pending for that step
