## ADDED Requirements

### Requirement: Simulate explicit directional target searches
Level 9 SHALL use the latest requested direction and faction to select the nearest eligible candidate within a supplied full cone width on finish. Without a fixture width the calls SHALL remain unresolved.

#### Scenario: Search crosses zero
- **WHEN** a candidate bearing near 2π lies within half the cone width of a facing near zero
- **THEN** the candidate participates in the search

#### Scenario: Replace input during a search
- **WHEN** a new input snapshot replaces one with an unfinished search
- **THEN** finishing the old search leaves the target unchanged
