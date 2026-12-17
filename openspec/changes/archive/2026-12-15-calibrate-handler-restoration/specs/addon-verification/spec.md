## ADDED Requirements
### Requirement: Replay error handler measurements
Candidate verification SHALL require each client's H10 error handler observations and replay every recorded session.
#### Scenario: Missing restoration evidence
- **WHEN** a recorded session lacks the setter result for restoring the original handler
- **THEN** that client cannot receive verification credit
#### Scenario: Error handler drift
- **WHEN** the handler call count for a protected call differs from a recorded session
- **THEN** candidate calibration fails
