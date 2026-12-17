## ADDED Requirements

### Requirement: Preserve slider orientation through XML inheritance
Level 9 SHALL apply slider orientation from inherited and inline XML while preserving the plain slider default.

#### Scenario: Use a standard options slider
- **WHEN** an addon creates a slider using OptionsSliderTemplate
- **THEN** the orientation is horizontal and the thumb is in the overlay layer

#### Scenario: Override an inherited orientation
- **WHEN** a slider declares vertical orientation over a horizontal template
- **THEN** its orientation is vertical
