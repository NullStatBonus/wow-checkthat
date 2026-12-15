## ADDED Requirements

### Requirement: One integration document revision per pull request
The gate SHALL allow the integration document revision to remain at the PR base or increase by one. Each document SHALL supply exactly one positive integer revision.

#### Scenario: Multiple development checkpoints
- **WHEN** the base is doc 8 and a later checkpoint still uses doc 9
- **THEN** the revision check passes

#### Scenario: Repeated increment
- **WHEN** the base is doc 8 and the staged document uses doc 10
- **THEN** the gate blocks the change and identifies the permitted revisions
