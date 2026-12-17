## ADDED Requirements

### Requirement: Consistent pilot release reports
Every RowCheck release comparison SHALL require the current integer verification format and reject contradictory probe or scenario details.

#### Scenario: Successful summary with contradictory details
- **WHEN** a live or offline report includes a different-build probe conflict field, a failed check or no missing-event result for a required event sequence
- **THEN** the gate rejects the report even if the scenario status is verified
