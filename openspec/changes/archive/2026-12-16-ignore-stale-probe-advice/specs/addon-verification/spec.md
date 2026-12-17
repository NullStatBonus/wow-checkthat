## ADDED Requirements

### Requirement: Avoid stale probe instructions

The guide SHALL exclude older probe runs from pending continuation, closure and calibration advice while retaining probe conflicts for review.

#### Scenario: Older session and older completed run

- **WHEN** the newest probe session predates the simulator and matches a completed run
- **THEN** the guide identifies the older probe and retains current unresolved checks
