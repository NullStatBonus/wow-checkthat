## ADDED Requirements

### Requirement: Interactive widget actions at level 9
Level 9 SHALL expose observable widget changes for history navigation, registered mouse phases, animation cancellation and texture transforms.

#### Scenario: A focused edit box recalls bounded history
- **WHEN** a test adds more lines than the XML or runtime capacity and navigates up
- **THEN** only the retained lines are available and clearing history preserves capacity

#### Scenario: A button passes a click through
- **WHEN** the test explicitly clicks a button using a pass-through mouse button
- **THEN** the target receives no mouse or click callbacks

#### Scenario: A frame stops pending animation
- **WHEN** the owner stops an active or paused animation group
- **THEN** advancing time cannot deliver its pending finish

#### Scenario: A frame rotates textures
- **WHEN** a frame rotates direct texture regions
- **THEN** their rotation and pivot change without rotating labels or child frames
