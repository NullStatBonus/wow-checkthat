## ADDED Requirements

### Requirement: Panel ownership and translation readiness
Level 9 SHALL match close requests to the active interaction and scope translation readiness to the current text.

#### Scenario: Unrelated panel closes
- **WHEN** a close request targets a different NPC interaction
- **THEN** the current interaction stays active

#### Scenario: Translation expires after replacement
- **WHEN** a previous text finishes translation after a new text replaces it
- **THEN** the stale timer cannot mark the new text ready
