## ADDED Requirements

### Requirement: Require selection-consistent evidence
Live verification SHALL reject a current result that contradicts its saved category, selected categories or step membership. The guide SHALL request export review before another run. Missing optional legacy fields SHALL remain supported.

#### Scenario: A completed step belongs to a disabled category
- **WHEN** a current run reports a pass but the saved selection excludes the step's category
- **THEN** the result cannot support a verified claim or a complete run writer

#### Scenario: An open result occurs twice in the saved order
- **WHEN** the same step ID appears twice in the order of an open run with passing assertions
- **THEN** the guide requests review and withholds the end command
