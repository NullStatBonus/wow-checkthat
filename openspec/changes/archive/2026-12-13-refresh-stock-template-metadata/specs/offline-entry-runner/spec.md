## ADDED Requirements

### Requirement: Reproducible stock template metadata
Level 9 SHALL use the matching stock XML timing, edit history and texture part data and preserve earlier levels during extraction.

#### Scenario: Stock templates are regenerated
- **WHEN** the pinned trees are processed for both clients
- **THEN** the Era group display retains the Vanilla comment and texture parts retain their declared atlases

#### Scenario: Committed metadata drifts
- **WHEN** UI source setup regenerates a different template slice
- **THEN** setup reports the difference without writing the committed file
