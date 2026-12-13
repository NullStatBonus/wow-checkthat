## ADDED Requirements

### Requirement: Keep quest reads consistent with character state
Level 9 SHALL distinguish quest IDs from log indices, preserve selection across removal of earlier entries and notify watch listeners on changes only.

#### Scenario: An explicit ID equals another quest's index
- **WHEN** the selected log index equals the ID supplied to a reward call for another quest
- **THEN** the explicit ID controls the result and the selection stays unchanged

#### Scenario: An invalid reward choice
- **WHEN** a quest offers two choices and a test selects the third
- **THEN** the quest and character money stay unchanged

### Requirement: Fail on missing simulator code
The harness SHALL report the original loader error if a required simulator module cannot load.

#### Scenario: Lua rejects a character model
- **WHEN** the compiler rejects a required module
- **THEN** startup stops with its diagnostic before any test can rely on a missing model
