## ADDED Requirements

### Requirement: Reviewed query inventory integrity
The inventory regression SHALL compare the full catalog and reject unrecognized return markers before classifying differences.

#### Scenario: A missing query marker is split into characters
- **WHEN** a fixture contains the individual letters of a missing marker as multiple return values
- **THEN** the regression fails even if the fixture classifies the query as an offline omission
