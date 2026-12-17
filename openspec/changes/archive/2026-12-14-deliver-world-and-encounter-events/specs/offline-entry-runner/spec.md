## ADDED Requirements

### Requirement: World and encounter state changes
The level 9 simulator SHALL expose numbered boss units, validate explicit encounter outcomes and deliver world, threat and unit changes after state updates.

#### Scenario: Encounter status
- **WHEN** a matching active encounter ends with explicit success and unit status records
- **THEN** the listener reads an inactive encounter during the end callback

#### Scenario: Roster and threat
- **WHEN** a boss moves slots or its threat changes
- **THEN** roster callbacks follow slot identity and threat callbacks use visible unit tokens

#### Scenario: World state
- **WHEN** a player crosses a known indoor boundary or returns from ghost to living
- **THEN** the corresponding callback has no payload

#### Scenario: Stable target
- **WHEN** a unit retains its GUID and its connection changes
- **THEN** the callback carries its token and current connection flag
