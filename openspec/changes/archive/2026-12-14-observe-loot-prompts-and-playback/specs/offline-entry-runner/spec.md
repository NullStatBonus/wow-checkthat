## ADDED Requirements

### Requirement: Stateful loot, prompt and playback fixtures
Level 9 SHALL retain server batch identity independently of local choices and derive notifications from explicit fixture transitions.

#### Scenario: End a roll batch
- **WHEN** a local choice removes a roll and the next server snapshot omits the batch
- **THEN** listeners receive completion once with the batch handle at the snapshot

#### Scenario: Finish sound playback
- **WHEN** a fixture finishes an active sound that requested notification
- **THEN** the handle stops playing and listeners receive that handle once

#### Scenario: Report performance warnings
- **WHEN** the UI submits a valid performance message
- **THEN** the harness records a local copy without transmitting it
