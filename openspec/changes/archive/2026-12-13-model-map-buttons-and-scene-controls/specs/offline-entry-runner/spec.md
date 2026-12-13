## ADDED Requirements

### Requirement: Map point and scene callbacks reflect active client state

Level 9 SHALL use the active client timer units, cache ownership and stock scene controls when exercising supported map points and pet selection.

#### Scenario: A timed area has no reading

- **WHEN** the fixture marks a point timed without an expiration
- **THEN** its timed flag remains true and the remaining time is absent

#### Scenario: Map data changes

- **WHEN** a Forever quest cache is cleared
- **THEN** the next task and quest reads rebuild their lists and the area cache remains valid

#### Scenario: A map pin is reused

- **WHEN** a Forever pin changes from animated highlight to bounty ring
- **THEN** its highlight is hidden and the ring is shown

#### Scenario: Select a stable pet

- **WHEN** a Forever pet has a valid scene and recognized specialty
- **THEN** the scene applies the corresponding background and updates the pet actor through the panning scene
