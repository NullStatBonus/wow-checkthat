## ADDED Requirements

### Requirement: Raid difficulty selection

Level 9 SHALL support distinct legacy raid preferences, preserve recorded idle answers and restrict changes by active instance and group state.

#### Scenario: Stock legacy size selection

- **WHEN** the loaded raid menu chooses a 25-player size with heroic difficulty
- **THEN** it selects legacy ID 6 and the normalized size is 4

#### Scenario: Cooldown and authorization

- **WHEN** a nonleader or a player on cooldown requests a new difficulty
- **THEN** the difficulty stays unchanged and no change event fires

#### Scenario: Allowed dynamic transition

- **WHEN** an eligible player selects an allowed new difficulty in a dynamic instance
- **THEN** the instance reflects the new selection and emits one change event
