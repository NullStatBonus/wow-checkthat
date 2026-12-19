## ADDED Requirements

### Requirement: Publish stock window coverage per client
The pinned check SHALL track named Blizzard window, dialog and tab candidates with source locations, load paths, known addon use, tested interactions and limits. It SHALL distinguish disabled or unavailable definitions, unverified candidates, supplied hosts and exercised stock windows. Only exercised behavior may earn functional credit.

#### Scenario: A source update changes coverage
- **WHEN** a selected declaration appears or disappears, a tested host fails to initialize, or a required interaction fails
- **THEN** the pinned check identifies the affected client and fails until the discrepancy is resolved

#### Scenario: A definition is available without stock behavior
- **WHEN** a name occurs only in unselected files, a client census or a supplied test fixture
- **THEN** the report identifies the evidence and does not grant that name stock interaction credit

#### Scenario: A dependent addon attaches to a window
- **WHEN** an addon attaches a control to a supported stock host, closes it and opens it again
- **THEN** checks verify the control identity, callback count and visibility and distinguish synthetic display evidence from native art
