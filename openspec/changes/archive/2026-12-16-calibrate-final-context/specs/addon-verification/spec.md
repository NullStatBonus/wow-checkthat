## ADDED Requirements

### Requirement: Same-frame inventory outcomes
Level 9 SHALL reproduce measured player gear result counts and idle cursor eligibility on both clients. The simulator SHALL distinguish the default collection filter group from explicit filter selections.

#### Scenario: Empty player gear slot
- **WHEN** a player gear slot from 1 through 19 contains no item
- **THEN** its item ID query returns zero results

#### Scenario: Empty cursor
- **WHEN** a tester requests automatic equipment with an empty cursor
- **THEN** the eligibility query returns true but no item moves

#### Scenario: Forever default filter group
- **WHEN** the Forever 71427 collection filters are at their defaults
- **THEN** the default filter query returns true while the collection group reports false
