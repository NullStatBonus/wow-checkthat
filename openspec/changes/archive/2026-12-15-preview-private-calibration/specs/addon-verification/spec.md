## ADDED Requirements

### Requirement: Private Forever calibration preview

A private preview SHALL compare only explicitly attributed observations from the latest saved Forever build against the same or an earlier reviewed simulator build. It SHALL grant no candidate credit.

#### Scenario: A selected comparison skips the sample

- **WHEN** the selected test consumes no private reading from the requested group
- **THEN** the preview fails even if the test process succeeds

#### Scenario: A candidate receives a newer sample

- **WHEN** candidate logging is active and a newer sample is supplied with preview enabled
- **THEN** the build mismatch still fails
