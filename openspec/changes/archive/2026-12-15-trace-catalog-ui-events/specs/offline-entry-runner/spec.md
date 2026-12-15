## ADDED Requirements

### Requirement: Scene and club stream refresh callbacks
Level 9 SHALL expose updated fixture data to refresh listeners on both clients.

#### Scenario: Changed scene catalog
- **WHEN** one snapshot changes multiple scene catalog rows
- **THEN** listeners receive one zero-argument UI_MODEL_SCENE_INFO_UPDATED after installation

#### Scenario: Empty club stream result
- **WHEN** an enabled club with pending streams receives an explicit empty list for the same ID
- **THEN** listeners receive CLUB_STREAMS_LOADED with that ID once and can read the empty list
