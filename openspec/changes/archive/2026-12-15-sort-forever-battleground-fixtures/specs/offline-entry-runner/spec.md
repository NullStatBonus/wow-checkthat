## ADDED Requirements

### Requirement: Sort configured Forever battleground rows
Level 9 SHALL sort Forever battlegrounds by explicit finite ranks and preserve the selected battlemaster.

#### Scenario: Move a selected battleground
- **WHEN** an addon sorts a catalog containing ranked and unranked rows
- **THEN** indexed queries use ascending rank, keep ties stable and put unranked rows last
- **AND** the battlemaster still refers to the same row

#### Scenario: No ranking evidence
- **WHEN** no row has a rank
- **THEN** the sort stays unresolved and the catalog retains its input order
