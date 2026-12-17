## ADDED Requirements

### Requirement: Client-specific quest pin lookup and sound clearing
Level 9 SHALL report matched raw pin lookup on Era and pending quest sound clearing on Forever as chosen behavior. Unmatched calls SHALL retain empty-call reporting.

#### Scenario: Collapsed header
- **WHEN** an Era quest remains on the selected map under a collapsed header
- **THEN** its one-based GetQuestPOIs index yields the quest ID even though the visible query skips it

#### Scenario: Pending quest sound
- **WHEN** a Forever addon clears a configured auto-accept kit
- **THEN** later play calls produce no new sound until a kit is supplied again and existing handles remain active
