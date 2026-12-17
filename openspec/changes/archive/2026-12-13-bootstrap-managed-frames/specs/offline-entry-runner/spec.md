## ADDED Requirements

### Requirement: Forever managed frame visibility
Level 9 on Forever SHALL store the visibility for each frame type before delivering the corresponding frame manager update.

#### Scenario: A frame joins after an update
- **WHEN** the stock manager registers a frame after its type was shown
- **THEN** the new frame receives the current visibility and a full refresh preserves it

#### Scenario: An addon queries visibility during an event
- **WHEN** the scenario delivers a frame manager update
- **THEN** the listener reads the supplied visibility with or without local Blizzard UI source
