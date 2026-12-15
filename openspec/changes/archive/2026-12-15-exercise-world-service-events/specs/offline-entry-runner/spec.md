## ADDED Requirements

### Requirement: Service lifecycles and display callbacks
Level 9 SHALL associate voice, battleground, mail, quest, language and nameplate changes with their matching identities and client event shapes.

#### Scenario: Late playback update
- **WHEN** playback has stopped or failed and a start arrives for that utterance
- **THEN** the stopped request stays inactive and emits no start

#### Scenario: Expired challenge snapshot
- **WHEN** an expired challenge snapshot is reapplied
- **THEN** a response cannot accept the expired challenge

#### Scenario: Same quest reward refresh
- **WHEN** a current quest keeps its ID while an item changes
- **THEN** the listener receives the item refresh without another greeting

#### Scenario: Language reorder
- **WHEN** a player reorders the same languages
- **THEN** listeners receive the list change without a language permission change
