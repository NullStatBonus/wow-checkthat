## ADDED Requirements

### Requirement: Repeated Forever companion and starter checks
The verifier SHALL accept matching current Forever refresh readings across profiles for H1, H2, H7, S1 and S11 and reject contradictory values.

#### Scenario: Two matching profiles
- **WHEN** the main and starter record the same fixed query results
- **THEN** the replay checks both profiles and credits each group once

#### Scenario: A result changes type
- **WHEN** a repeated result switches between true and one
- **THEN** the verifier rejects the conflicting profiles

#### Scenario: Only channel chat was observed
- **WHEN** the current capture contains only a channel line with the Forever hunter color
- **THEN** the line replays and the missing chat scenes still prevent a pass
