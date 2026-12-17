## ADDED Requirements

### Requirement: Observe loot refreshes, prompts and playback
The event probe SHALL exercise loot window updates, interaction requests, pet renames and playback transitions on both clients.

#### Scenario: Refresh master loot
- **WHEN** a selected master loot slot changes quantity and candidates under the same handle
- **THEN** listeners observe a slot update and a master list refresh

#### Scenario: Receive interaction requests
- **WHEN** a dead player receives a resurrection offer and later visits a spirit healer as a ghost
- **THEN** the probe records separate resurrection and XP loss prompts
