## ADDED Requirements

### Requirement: Identify addon-inferred results
The simulator SHALL keep addon-inferred score pairs distinct from measured answers and unsupplied defaults. Inferred calls SHALL remain traceable and SHALL limit confidence.

#### Scenario: Era completed match
- **WHEN** a completed Era battleground supplies current and maximum points per team
- **THEN** a score callback reads the supplied pair for its requested team, with an inferred scope and conditional confidence

#### Scenario: No score for this team
- **WHEN** the requested team is absent or its match has been replaced
- **THEN** the ordinary default remains visible without deriving a score from the winner

#### Scenario: Other clients
- **WHEN** a Forever addon reads the same API
- **THEN** the Era inference supplies no answer
