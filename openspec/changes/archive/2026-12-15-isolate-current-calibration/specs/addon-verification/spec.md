## ADDED Requirements

### Requirement: Independent current calibration scenes
During the Forever 71309 to 71346 migration the verifier SHALL evaluate each required group using 71346 sessions alone. An eligible group SHALL still require a successful current replay before a live claim.

#### Scenario: Only an older session supplies a chat scene
- **WHEN** current sessions cover CHANNEL, SYSTEM and YELL but only an archived session covers SAY
- **THEN** readiness names SAY and the candidate check stops before archive creation

#### Scenario: Current sessions independently cover all required scenes
- **WHEN** current sessions cover the entire group alongside older sessions
- **THEN** the archived sessions do not block a current replay and cannot supply any of its inputs
