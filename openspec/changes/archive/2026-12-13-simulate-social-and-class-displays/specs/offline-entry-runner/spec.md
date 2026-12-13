## ADDED Requirements

### Requirement: Level 9 social and class display updates

The level 9 runner SHALL route supported chat and warning events and refresh social and class controls from the active fixture.

#### Scenario: A legacy edit box sends text

- **WHEN** the Era send alias receives a whisper or an inert command
- **THEN** it uses the same offline parser and history as the edit box without evaluating pasted code

#### Scenario: Boss emotes are cleared

- **WHEN** an ordinary raid warning and a boss emote are visible and the runner delivers the clear event
- **THEN** the warning remains visible and the boss emote is removed

#### Scenario: Voice controls are reused

- **WHEN** the voice slider receives a new member context and then a user change
- **THEN** only the current member receives the change and a display refresh does not write a new volume

#### Scenario: Social rows are reused

- **WHEN** a supported reputation or friend frame refreshes a row for a different record
- **THEN** the row reflects the current record and clears stale display state

#### Scenario: A multicast choice changes

- **WHEN** a seeded action slot receives a different permitted choice
- **THEN** the new action is readable and the runner signals the changed slot
