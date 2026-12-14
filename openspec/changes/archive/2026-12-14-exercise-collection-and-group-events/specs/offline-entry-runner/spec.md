## ADDED Requirements

### Requirement: Collection and group callback details
The simulator SHALL identify newly collected mounts, abandoned quests, current and previous talent groups and the unit whose player flags changed.

#### Scenario: Replace a collection
- **WHEN** a mount remains collected and another becomes collected
- **THEN** only the newly collected ID generates a mount addition

#### Scenario: Abandon a normal quest
- **WHEN** the player abandons a quest
- **THEN** the removal callback carries the quest ID and Forever adds a false replay flag
