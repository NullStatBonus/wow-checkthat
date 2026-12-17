## ADDED Requirements

### Requirement: Calendar and auction responses
Level 9 SHALL keep service errors distinct from successful updates.

#### Scenario: Calendar request ends with a player error
- **WHEN** a pending calendar operation clears with a named player error
- **THEN** the listener sees the pending state clear and receives the reason and player name

#### Scenario: Forever browse was dropped
- **WHEN** a fixture drops the next ready auction request
- **THEN** it emits a dropped message without publishing results or consuming a later browse failure

### Requirement: Activity callback attribution
The catalog probe SHALL exercise progression and chat changes through matching client fixtures.

#### Scenario: Trial money reaches the limit
- **WHEN** a trial fixture crosses its configured money cap
- **THEN** listeners receive the cap notice alongside the money update

#### Scenario: Forever pet battle message
- **WHEN** a combat log line arrives during an active pet battle
- **THEN** the chat event retains the Forever message signature
