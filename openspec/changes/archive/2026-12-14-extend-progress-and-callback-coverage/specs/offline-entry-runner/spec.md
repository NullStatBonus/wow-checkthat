## ADDED Requirements

### Requirement: Use per-client callback metadata
Level 9 SHALL read callback flags from the selected event manifest and accept earlier manifests without flags.

#### Scenario: Original event manifest
- **WHEN** an event exists but has no callback flag
- **THEN** its validity remains true and its callback query returns false
