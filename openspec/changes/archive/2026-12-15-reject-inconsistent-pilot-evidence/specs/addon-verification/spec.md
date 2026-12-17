## ADDED Requirements

### Requirement: Consistent live step histories
The candidate gate SHALL require an empty unresolved observation map and a list for each step containing a finished match and only matches, open matches or stale plan, version or build results.

#### Scenario: Conflicting summary
- **WHEN** a live step reports both a match and missing evidence
- **THEN** the gate rejects the claim
