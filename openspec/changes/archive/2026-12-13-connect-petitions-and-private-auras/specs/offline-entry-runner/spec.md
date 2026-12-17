## ADDED Requirements

### Requirement: Stock aura dependencies and native interaction state
At level 9 the runner SHALL resolve Forever aura tooltip dependencies before loading aura buttons and SHALL use the current petition and questgiver fixtures for native interaction calls on both clients.

#### Scenario: Aura tooltip routing
- **WHEN** Forever stock buttons display ordinary and private auras
- **THEN** each tooltip receives the unit and aura identifier for that button

#### Scenario: Sign and rename
- **WHEN** an eligible player signs a guild petition
- **THEN** the next refresh shows one additional signature and disables signing
- **AND** only the owner can rename the petition

#### Scenario: Close the petition
- **WHEN** the player closes a petition twice
- **THEN** no petition or signature rows remain active

#### Scenario: Questgiver selection
- **WHEN** the questgiver offers a quest different from the selected log entry
- **THEN** objective text, honor and title queries reflect the offered quest
