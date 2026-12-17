## ADDED Requirements

### Requirement: Model shared color operations

Level 9 SHALL convert normalized RGB, HSV and HSL components and preserve alpha for GetHSL. Text color markup SHALL use the opaque RGB code. CTProbe SHALL include fixed conversion inputs in its read-only fixture list.

#### Scenario: An achromatic input
- **WHEN** an addon converts identical red, green and blue components to HSV
- **THEN** the hue is −1 and saturation is zero

#### Scenario: A transparent color
- **WHEN** a color has alpha 0.2
- **THEN** GetHSL preserves 0.2 and text markup uses opaque alpha
