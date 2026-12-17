## ADDED Requirements

### Requirement: Widget queries reflect independent state across client families

At level 9 the runner SHALL use per-object state for supported frame controls, tooltip records, model geometry, animation and text queries on clients exposing those methods.

#### Scenario: Layer state belongs to one frame

- **WHEN** an addon disables one draw layer on one frame
- **THEN** that layer reports disabled there and stays enabled on an untouched frame

#### Scenario: Copy a tooltip

- **WHEN** a tooltip copies another tooltip and the original changes
- **THEN** the copy keeps its own contents
