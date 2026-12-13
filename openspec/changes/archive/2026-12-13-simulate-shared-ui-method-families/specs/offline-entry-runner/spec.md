## ADDED Requirements

### Requirement: Shared controls preserve receiver state
Level 9 SHALL keep settings, message history and map state local to each receiver while sharing their client-defined callbacks.

#### Scenario: Combined controls
- **WHEN** an addon constructs a checkbox and a slider in the same row
- **THEN** both settings, labels and the slider options remain accessible through the row

#### Scenario: Scrolling messages
- **WHEN** an addon creates a scrolling message frame and changes its size
- **THEN** the intrinsic size handler invalidates line layout without discarding history

#### Scenario: Separate maps
- **WHEN** an addon adds a data provider to one canvas
- **THEN** provider ownership and event registrations apply to that canvas

### Requirement: Forever viewer caches
The level 9 runner SHALL resolve Forever viewer data from the active fixture and preserve older totem return shapes.

#### Scenario: Timed totem
- **WHEN** a Forever totem supplies a rate and spell ID
- **THEN** the viewer can use those fields and reuse the current frame's cache

#### Scenario: Legacy fixture
- **WHEN** a totem supplies neither optional field
- **THEN** GetTotemInfo retains the original five results
