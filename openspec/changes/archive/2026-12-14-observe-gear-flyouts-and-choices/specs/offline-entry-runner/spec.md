## ADDED Requirements

### Requirement: Widget callbacks and model state
Level 9 SHALL dispatch stored function attributes and use existing camera and unit state for model queries.

#### Scenario: Refresh a unit
- **WHEN** the selected unit's outfit changes and the model refreshes
- **THEN** the model refreshes its appearance using the stored unit selection

#### Scenario: Project a visible point
- **WHEN** a scene projects a point along the camera axis inside the clip range
- **THEN** the result includes viewport coordinates and depth

#### Scenario: Request another player choice
- **WHEN** a Forever choice has a positive reroll allowance and the addon requests another choice
- **THEN** the request is visible and the current choice remains until the next fixture update
