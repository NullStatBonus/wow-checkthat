## ADDED Requirements

### Requirement: Preserve explicitly empty fields on character queries
At level 9 the runner SHALL preserve the measured nil fields for missing units, auras, ranges, items, spells, forms, map positions and quest objectives. It SHALL retain an explicit false range result.

#### Scenario: Absent focus
- **WHEN** an addon counts the results of UnitGUID for a missing focus
- **THEN** it receives one nil

#### Scenario: Absent objective
- **WHEN** an addon asks GetQuestLogLeaderBoard for a missing objective
- **THEN** it receives three nils

#### Scenario: Known target outside range
- **WHEN** a fixture explicitly marks the target out of range
- **THEN** the item and spell range queries return false

#### Scenario: Absent unit position
- **WHEN** an addon queries UnitPosition for an absent focus
- **THEN** Era returns four nils and Forever returns three nils followed by zero
