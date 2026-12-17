## ADDED Requirements

### Requirement: Channel display and feature availability at level 9
Level 9 SHALL separate active chat membership from display rows and distinguish user access from client feature availability.

#### Scenario: A header precedes General
- **WHEN** the joined General channel is displayed after a header
- **THEN** the roster uses the display index and the fourth display result identifies the local channel

#### Scenario: An idle measurement exists
- **WHEN** a measured display count answers the call without a channel fixture
- **THEN** the report records the measurement without recording a chosen fallback

#### Scenario: A test assumes an empty channel list
- **WHEN** addon code reads the active count or local General ID without a membership fixture or measurement
- **THEN** the chosen default lowers confidence and explicit empty membership removes this assumption

#### Scenario: The player is solo
- **WHEN** a realm exposes raid list access
- **THEN** access does not imply membership in a raid
