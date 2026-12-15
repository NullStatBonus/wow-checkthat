## ADDED Requirements

### Requirement: Error handler startup evidence
The H10 collector SHALL require a matching companion build and a callable prior handler before replacement. Replay SHALL compare the companion startup handler and require restoration.

#### Scenario: Previous build retained
- **WHEN** the most recent companion reading belongs to another build
- **THEN** H10 waits without replacing the handler
