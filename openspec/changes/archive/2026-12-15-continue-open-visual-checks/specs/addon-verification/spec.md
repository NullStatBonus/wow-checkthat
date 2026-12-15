## ADDED Requirements

### Requirement: Continue unfinished checks in the original run
The handoff SHALL list pending selected steps on matching open runs before recommending a new import or treating the run as ready to end. Pending steps SHALL supply no verification credit.

#### Scenario: Automatic results precede a visual decision
- **WHEN** the three automatic RowCheck results match and the selected visual card is pending
- **THEN** the guide directs the player to the open visual card and withholds the focus and end commands

#### Scenario: The player finishes the open run
- **WHEN** the player confirms the visible row, its evidence agrees and the finished run is exported
- **THEN** all four checks match and no pending card remains

#### Scenario: A stale run is still open
- **WHEN** the version, plan digest or applicable build differs
- **THEN** that pending card cannot divert the player to the stale run
