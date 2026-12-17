## ADDED Requirements

### Requirement: Local request and recovery transitions
Level 9 SHALL resolve spirit healer, mail, duel and exit requests from current scenario state on both clients.

#### Scenario: Healer wave
- **WHEN** a ghost accepts an available wave
- **THEN** only the current pending acceptance can revive the ghost
- **AND** cancellation, expiration or player replacement invalidates stale requests

#### Scenario: Zone exit
- **WHEN** a scenario permits resurrection and supplies an exit destination
- **THEN** leaving the zone restores the ghost and selects that destination

#### Scenario: Draft clear
- **WHEN** there is insufficient space for all staged bag attachments
- **THEN** clearing the draft leaves the draft and bags unchanged

#### Scenario: Peer invitation
- **WHEN** a scenario supplies a duel request and the player accepts then forfeits
- **THEN** the request clears and a single finish event fires

#### Scenario: Exit cancellation
- **WHEN** a cancellation callback requests cancellation again
- **THEN** only one cancellation event fires and the offline session stays active
