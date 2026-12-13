## ADDED Requirements

### Requirement: Character identity across view changes

The level 9 simulator SHALL keep supported quest, profession, bank and unit views consistent with the current character fixture.

#### Scenario: Collapsed quest category

- **WHEN** a player collapses a header before a selected quest
- **THEN** the visible row changes but the selected quest and any pending abandonment retain their original identity
