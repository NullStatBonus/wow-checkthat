## ADDED Requirements

### Requirement: Renderable widget classification
Level 9 SHALL treat C_Widget.IsRenderableWidget as a chosen query for current-client region objects on Era and Forever.

#### Scenario: Hidden button
- **WHEN** an addon hides a button and asks about the button and its texture
- **THEN** both remain renderable and the result limits confidence to PARTIAL

#### Scenario: Non-region objects
- **WHEN** an addon passes a font, animation, animation group or ordinary table
- **THEN** the query returns false without invoking addon methods
