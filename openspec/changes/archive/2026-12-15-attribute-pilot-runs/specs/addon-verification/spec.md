## ADDED Requirements

### Requirement: Attribute complete pilot sequences
Candidate verification SHALL require a finished run matching every pilot step per client and distinguish its writer version from the candidate.

#### Scenario: Separate runs match different steps
- **WHEN** all steps match across runs but no run matches them all
- **THEN** general verification retains the individual matches and the candidate checker refuses the pilot claim

#### Scenario: Earlier export writer
- **WHEN** a finished matching run was saved by an earlier version
- **THEN** the summary records that writer separately without exposing the run identity
