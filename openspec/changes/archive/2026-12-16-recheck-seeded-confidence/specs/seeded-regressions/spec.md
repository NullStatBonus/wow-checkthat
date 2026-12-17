## ADDED Requirements

### Requirement: Recheck clean controls across verification tools

The seeded runner, author report and packaged pilot SHALL check clean scenario names, counts and recorded limitations before accepting a HIGH rating for the seeded controls.

#### Scenario: Missing clean scenario with a successful defect list
- **WHEN** a client reports every defect detected but omits a clean scenario
- **THEN** its offline verdict and the combined seeded result fail

#### Scenario: Contradictory runtime evidence
- **WHEN** a HIGH control summary reports handled errors, failed tests, mock answers or guessed keys
- **THEN** the controls cannot support verification
