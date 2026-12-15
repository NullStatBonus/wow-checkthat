## ADDED Requirements

### Requirement: Restricted infrastructure shares the fixture registry

Level 9 SHALL use one registry for handles and snippets when the pinned restricted infrastructure is complete.

#### Scenario: Incomplete module

- **WHEN** the source omits a required restricted table primitive
- **THEN** the fallback handle registry remains usable

### Requirement: Revision-specific account and activity fixtures

Level 9 SHALL use the selected client payload for connection and quest removal changes and expose configured help replies.

#### Scenario: Ticket absence

- **WHEN** a hook requests a web ticket with an explicit false ticket fixture
- **THEN** the next frame delivers a negative ticket reply with eight arguments

#### Scenario: Replay quest removal

- **WHEN** a replay quest leaves the quest snapshot
- **THEN** both clients deliver the quest ID and Forever adds the replay flag
