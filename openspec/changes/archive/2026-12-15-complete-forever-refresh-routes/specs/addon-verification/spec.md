## ADDED Requirements

### Requirement: Focused character and play readings
The refresh checklist SHALL account for each required Forever calibration group once. The character batch SHALL read stats, specializations and item flags. Play mode SHALL isolate seven additional scenes from the standard watch.

#### Scenario: Player changes scene modes
- **WHEN** the player changes from play to watch
- **THEN** the hover prompt disappears and the probe stops collecting play events

### Requirement: Select readings by source build
Candidate calibration SHALL isolate snapshot paths and validate observation origins before selecting the newest reviewed readings. Only current readings SHALL earn replay credit.

#### Scenario: Historical profile remains in the save
- **WHEN** a 71427 scene has a complete current reading and an older 71346 profile
- **THEN** the current reading can pass independently and the older profile supplies no current evidence
