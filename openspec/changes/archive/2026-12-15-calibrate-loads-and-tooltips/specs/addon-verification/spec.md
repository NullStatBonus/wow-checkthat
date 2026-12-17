## ADDED Requirements

### Requirement: Calibrate load outcomes, idle queries and tooltip shapes
Verification SHALL require H4, I12, M15 and T3 readings and matching offline replays for each client.

#### Scenario: A stock addon exists but cannot load
- **WHEN** the simulated client receives a load request for an addon recorded as incompatible with the game type
- **THEN** it returns false and WRONG_GAME_TYPE without firing ADDON_LOADED

#### Scenario: A timer loads XML
- **WHEN** a callback loads a valid addon containing an inline XML handler
- **THEN** the loader compiles that handler and runs it without exposing host file loaders

#### Scenario: A recorded idle profile opens a tooltip
- **WHEN** a test supplies synthetic character data and tooltip lines
- **THEN** the replay compares the recorded query tuples and tooltip shapes, including spell title color and the first setter result
