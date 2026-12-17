## ADDED Requirements

### Requirement: Forever console and item profile isolation
Level 9 SHALL preserve historical CVar metadata and explicit item links when replaying recorded Forever profiles.

#### Scenario: Replay a different source build
- **WHEN** C3 selects Forever 71427
- **THEN** the replay uses its recorded security flag and default marker without replacing player overrides

#### Scenario: Change the item link class
- **WHEN** the player changes between Mage and Rogue on Forever
- **THEN** generated item links use the recorded class field and explicit links remain unchanged

#### Scenario: Replay an extended tooltip
- **WHEN** T4 runs for Forever 71427
- **THEN** the replay supplies the two synthetic footer rows only with consistent T3 evidence for the same build and profile
