## ADDED Requirements

### Requirement: Shared recorded widget state
Historical W23 replay SHALL enable the bundled recordings. Level 9 SHALL preserve assigned texture regions across reads and use only type-matched recordings for fresh defaults.

#### Scenario: Button receives an existing texture
- **WHEN** an addon sets a normal texture to an existing region and then changes its file
- **THEN** the original region reports the new file and no new region appears

#### Scenario: Fresh cooldown
- **WHEN** an addon requests the countdown font string
- **THEN** the result is the existing cooldown region

#### Scenario: Font width before manual sizing
- **WHEN** the recorded text metrics run on a font string without an assigned width
- **THEN** the initial width reading does not limit the line length
