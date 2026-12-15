## ADDED Requirements

### Requirement: Round and progression evidence
The level 9 coverage exercise SHALL use addon listeners for pet battle transitions on both pins and keystone and covenant fixtures on Forever.

#### Scenario: Changed pet
- **WHEN** a team changes its active pet and the fixture completes a round
- **THEN** the listener records the owner and round callbacks

#### Scenario: Covenant fixture
- **WHEN** the selected covenant changes to a known ID and supplies calling slots
- **THEN** the listener observes the choice and the requested calling reply
