## ADDED Requirements

### Requirement: Completed tutorial navigation
Level 9 SHALL return the closest flagged tutorial ID in the requested direction.

#### Scenario: Navigate sparse history
- **WHEN** the test flags tutorials 2, 5 and 10 and requests the next completed tutorial from 5
- **THEN** the result is 10

#### Scenario: Detect a boost scenario
- **WHEN** the pinned Forever bootstrap reads a scenario of the boost tutorial type
- **THEN** its scenario check returns true
