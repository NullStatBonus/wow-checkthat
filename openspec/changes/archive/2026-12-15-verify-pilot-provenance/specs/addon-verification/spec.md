## ADDED Requirements

### Requirement: Keep pilot evidence consistent with the candidate and capture

The verification tools SHALL reject contradictory plan ordering and source attribution and preserve accepted observations across same-run reloads.

#### Scenario: Reordered saved plan

- **WHEN** known steps in a saved selection contradict the matching plan order
- **THEN** the selection cannot earn verified credit or supply a failed fact fixture
- **AND** asynchronous completion alone is valid

#### Scenario: Conflicting report metadata

- **WHEN** the default report includes UI providers, declared pins differ from the verified client pin, or a complete run writer is newer than the candidate
- **THEN** the candidate command rejects the claim

#### Scenario: Resuming the Forever probe

- **WHEN** an accepted observation already exists for the same run
- **THEN** the listener preserves it and arms only outstanding observations
