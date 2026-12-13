## ADDED Requirements
### Requirement: Guard a focused start
The /ct focus command SHALL verify the client, loaded addon version, plan digest and category selection before starting a run.
#### Scenario: Stale handoff
- **WHEN** a binding differs or the character has an open run
- **THEN** no run starts and existing progress remains
#### Scenario: Correct selection
- **WHEN** every binding matches
- **THEN** the selected categories run with the imported plan digest and previous picker preferences remain
