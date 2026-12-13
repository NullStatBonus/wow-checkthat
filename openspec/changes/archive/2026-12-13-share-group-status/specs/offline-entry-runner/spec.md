## ADDED Requirements

### Requirement: Category and loot ownership queries

Level 9 SHALL use the active group for offline membership and explicit master looter selection.

#### Scenario: Other party category

- **WHEN** an instance group has a disconnected member
- **THEN** the active group query returns true and the home party query returns false

#### Scenario: Promotion changes raid order

- **WHEN** leadership changes after selecting the local player as loot master
- **THEN** IsMasterLooter remains true and the raid roster master flag follows the player to the new index

#### Scenario: Legacy roster flags

- **WHEN** an older fixture supplies a member masterLooter flag without a loot method
- **THEN** GetRaidRosterInfo retains the supplied flag
