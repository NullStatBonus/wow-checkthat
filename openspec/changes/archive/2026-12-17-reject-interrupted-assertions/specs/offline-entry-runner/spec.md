## ADDED Requirements

### Requirement: Completed assertion attempts
A required scenario SHALL receive credit for a label only when all started assertions with that label complete successfully.

#### Scenario: Metamethod throws during comparison
- **WHEN** a test catches an error from a comparison or message formatter and repeats the label successfully after reload
- **THEN** the required label remains missing and the passing test has an unverified scenario

#### Scenario: Nested success
- **WHEN** nested assertions with one required label both succeed
- **THEN** the label receives credit
