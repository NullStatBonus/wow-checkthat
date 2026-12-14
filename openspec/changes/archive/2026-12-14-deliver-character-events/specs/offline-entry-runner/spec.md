## ADDED Requirements

### Requirement: Dispatch character transitions
Level 9 SHALL deliver changed stats, party availability, spellbook, form, rest, vendor and flight events through existing state.

#### Scenario: Accepted spell
- **WHEN** a player completes target selection
- **THEN** the sent event shares the cast GUID with the start or success event

#### Scenario: Retained member
- **WHEN** a retained party member disconnects
- **THEN** the disable event identifies the current unit token
