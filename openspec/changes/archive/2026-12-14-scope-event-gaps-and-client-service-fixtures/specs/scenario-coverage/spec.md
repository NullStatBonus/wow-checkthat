## ADDED Requirements

### Requirement: Event scope preserves raw delivery statistics
The inventory SHALL partition unobserved event names into active, deferred and restricted groups while preserving all delivery denominators.

#### Scenario: Disabled feature with exact evidence
- **WHEN** a matching build supplies a single false availability result for a reviewed event
- **THEN** the event retains its gate and remains unobserved

#### Scenario: Inconclusive evidence
- **WHEN** evidence is stale, ambiguous or a player preference
- **THEN** the event remains active

#### Scenario: Empty stock global
- **WHEN** the pinned script path and empty implementation match a reviewed global
- **THEN** the inventory identifies a client hook without simulated behavior credit
